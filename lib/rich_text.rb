# frozen_string_literal: true

module RichText
  DESCRIPTION_MAX_LENGTH = 500
  DESCRIPTION_WORD_BREAK_THRESHOLD_LENGTH = 450
  URL_UNSAFE_CHARS = "[^\\w!#$%&*,./:;=?@_~^\\-]"

  def self.new(format, text)
    case format
    when "html" then HTML.new(text || "")
    when "markdown" then Markdown.new(text || "")
    when "text" then Text.new(text || "")
    end
  end

  def self.reset_state
    @gsub_pairs_for_linkify_detection = nil
  end

  def self.gsub_pairs_for_linkify_detection
    @gsub_pairs_for_linkify_detection ||=
      Array
      .wrap(Settings.linkify&.detection_rules)
      .select { |rule| rule.path_template && rule.patterns.is_a?(Array) }
      .flat_map do |rule|
        expanded_path = "#{rule.host || "#{Settings.server_protocol}://#{Settings.server_url}"}/#{rule.path_template}"
        rule.patterns
            .grep(String)
            .map { |pattern| [Regexp.new("(?<=^|#{URL_UNSAFE_CHARS})#{pattern}", Regexp::IGNORECASE, :timeout => 1), expanded_path] }
      end
  end

  def self.auto_link(text, mode = :urls, before: nil, after: nil)
    link_attr = 'rel="nofollow noopener noreferrer" dir="auto"'
    html = ERB::Util.html_escape(text)
    html = before.call(html) if before
    Rinku.auto_link(html, mode, link_attr, &after).html_safe
  end

  class SimpleFormat
    include ActionView::Helpers::TextHelper
    include ActionView::Helpers::OutputSafetyHelper

    def sanitize(text, _options = {})
      Sanitize.clean(text, Sanitize::Config::OSM).html_safe
    end
  end

  class Base < String
    def image
      nil
    end

    def image_alt
      nil
    end

    def description
      nil
    end

    def truncate_html(max_length = nil, img_length = 1000)
      html_doc = to_html
      return html_doc if max_length.nil?

      doc = Nokogiri::HTML::DocumentFragment.parse(html_doc)
      keep_or_discards = %w[p h1 h2 h3 h4 h5 h6 pre a table ul ol dl]
      accumulated_length = 0
      exceeded_node_parent = nil
      truncated = false

      doc.traverse do |node|
        if accumulated_length >= max_length
          if node == exceeded_node_parent
            exceeded_node_parent = node.parent
            node.remove if keep_or_discards.include?(node.name)
          else
            node.remove
          end
          next
        end

        next unless node.children.empty?

        if node.text?
          accumulated_length += node.text.length
        elsif node.name == "img"
          accumulated_length += img_length
        end

        if accumulated_length >= max_length
          truncated = true
          exceeded_node_parent = node.parent
          node.remove
        end
      end

      {
        :truncated => truncated,
        :html => doc.to_html.html_safe
      }
    end

    protected

    def simple_format(text)
      SimpleFormat.new.simple_format(text, :dir => "auto")
    end

    def sanitize(text)
      Sanitize.clean(text, Sanitize::Config::OSM).html_safe
    end

    def linkify(text, mode = :urls, hosts: true, paths: true)
      @link_map = {}
      RichText.auto_link(text, mode, :before => lambda { |html|
        html = expand_link_shorthands(html) if paths
        html = expand_host_shorthands(html) if hosts
        html = expand_tag_shorthands(html) if paths

        html
      }, :after => lambda { |url|
        url = shorten_tag_link(url) if paths
        url = shorten_hosts(url) if hosts
        url = shorten_link(url) if paths

        url
      }).delete(" ").html_safe
    end

    private

    def expand_link_shorthands(text)
      RichText
        .gsub_pairs_for_linkify_detection
        .reduce(text) { |text, (pattern, replacement)| text.gsub(pattern, replacement) }
    end

    def expand_tag_shorthands(text)
      # Does the text look like it contains a key=* or key=value pattern?
      wiki_safe_key_chars = "\\w[\\wÀ-ʯ,.:-]*\\w"
      wiki_safe_value_chars = "[\\p{Word},.:;+%/-]*\\p{Word}"
      tag_pattern = /(?<=^|#{URL_UNSAFE_CHARS})\b(#{wiki_safe_key_chars}) ?= ?((\*|\.{3})|#{wiki_safe_value_chars})/

      match = text.match?(tag_pattern)

      return text unless match

      # Route each component through the tag_linker lib methods
      text.gsub(tag_pattern) do
        key = Regexp.last_match(1)
        value = Regexp.last_match(2)
        value_placeholder = Regexp.last_match(3)

        key_link = TagParser.parse_key(key).then do |hash|
          @link_map[hash[:url]] = hash[:text] if hash[:url]
          hash[:url] || hash[:text]
        end

        value_link = [value_placeholder]
        unless value == value_placeholder
          value_link = TagParser.parse_value(key, value).filter_map do |hash|
            next if hash[:widget]

            @link_map[hash[:url]] = hash[:text] if hash[:url]
            hash[:url] || hash[:text]
          end
        end

        " #{key_link} = #{value_link.join(' ; ')} "
      end
    end

    def expand_host_shorthands(text)
      Array
        .wrap(Settings.linkify&.normalisation_rules)
        .select { |rule| rule.host_replacement && rule.hosts&.any? }
        .reduce(text) do |text, rule|
          text.gsub(/(?<=^|#{URL_UNSAFE_CHARS})\b#{Regexp.escape(rule.host_replacement)}/) do
            "#{Settings.server_protocol}://#{rule.hosts[0]}"
          end
        end
    end

    def shorten_hosts(url)
      Array
        .wrap(Settings.linkify&.normalisation_rules)
        .reduce(url) { |url, rule| shorten_host(url, rule) }
    end

    def shorten_link(url)
      Array.wrap(Settings.linkify&.display_rules)
           .select { |rule| rule.pattern && rule.replacement }
           .reduce(url) { |url, rule| url.sub(Regexp.new(rule.pattern), rule.replacement) }
    end

    def shorten_tag_link(url)
      @link_map.fetch(url, url)
    end

    def shorten_host(url, rule)
      %r{^(https?://([^/]*))(.*)$}.match(url) do |m|
        scheme_host, host, path = m.captures
        if rule.hosts&.include?(host)
          path = path.sub(Regexp.new(rule.optional_path_prefix || ""), "")
          if rule.host_replacement
            "#{rule.host_replacement}#{path}"
          else
            "#{scheme_host}#{path}"
          end
        end || url
      end || url
    end
  end

  class HTML < Base
    def to_html
      linkify(simple_format(self), :paths => false)
    end

    def to_text
      to_s
    end
  end

  class Markdown < Base
    def to_html
      linkify(sanitize(document.to_html), :all, :paths => false)
    end

    def to_text
      to_s
    end

    def image
      @image_element = first_image_element(document.root) unless defined? @image_element
      @image_element.attr["src"] if @image_element
    end

    def image_alt
      @image_element = first_image_element(document.root) unless defined? @image_element
      @image_element.attr["alt"] if @image_element
    end

    def description
      return @description if defined? @description

      @description = first_truncated_text_content(document.root)
    end

    private

    def document
      return @document if @document

      @document = Kramdown::Document.new(self)

      should_get_dir_auto = lambda do |el|
        dir_auto_types = [:p, :header, :codespan, :codeblock, :pre, :ul, :ol, :table, :dl, :math]
        return true if dir_auto_types.include?(el.type)
        return true if el.type == :a && el.children.length == 1 && el.children[0].type == :text && el.children[0].value == el.attr["href"]

        false
      end

      add_dir = lambda do |element|
        element.attr["dir"] ||= "auto" if should_get_dir_auto.call(element)
        element.children.each(&add_dir)
      end
      add_dir.call(@document.root)

      @document
    end

    def first_image_element(element)
      return element if image?(element) && element.attr["src"].present?

      element.children.find do |child|
        nested_image = first_image_element(child)
        break nested_image if nested_image
      end
    end

    def first_truncated_text_content(element)
      if paragraph?(element)
        truncated_text_content(element)
      else
        element.children.find do |child|
          text = first_truncated_text_content(child)
          break text unless text.nil?
        end
      end
    end

    def truncated_text_content(element)
      text = +""

      append_text = lambda do |child|
        if (value = text_value(child))
          text << value
        else
          child.children.each do |c|
            append_text.call(c)
            break if text.length > DESCRIPTION_MAX_LENGTH
          end
        end
      end
      append_text.call(element)

      return nil if text.blank?

      text_truncated_to_word_break = text.truncate(DESCRIPTION_MAX_LENGTH, :separator => /(?<!\s)\s+/)

      if text_truncated_to_word_break.length >= DESCRIPTION_WORD_BREAK_THRESHOLD_LENGTH
        text_truncated_to_word_break
      else
        text.truncate(DESCRIPTION_MAX_LENGTH)
      end
    end

    # Kramdown doesn't only put text in text elements, for example an
    # apostrophe is turned into a separate smart quote element
    def text_value(element)
      case element.type
      when :text, :codespan, :abbreviation
        element.value
      when :entity
        # numeric entities can refer to code points which aren't valid characters
        element.value.char&.scrub("")
      when :smart_quote
        Kramdown::Utils::Entities.entity(element.value.to_s).char
      when :typographic_sym
        Kramdown::Converter::Html::TYPOGRAPHIC_SYMS[element.value].map(&:char).join
      end
    end

    def image?(element)
      element.type == :img || (element.type == :html_element && element.value == "img")
    end

    def paragraph?(element)
      element.type == :p || (element.type == :html_element && element.value == "p")
    end
  end

  class Text < Base
    def to_html
      linkify(simple_format(ERB::Util.html_escape(self)))
    end

    def to_text
      to_s
    end

    # Display names of users on this site that the text links to,
    # whether written as "@name" or as a pasted profile URL
    def mentioned_display_names
      user_prefix = "#{Settings.server_protocol}://#{Settings.server_url}/user/"

      Nokogiri::HTML::DocumentFragment.parse(to_html)
                                      .css("a[href^='#{user_prefix}']")
                                      .filter_map { |link| link["href"].delete_prefix(user_prefix).split(%r{[/?#]}).first }
                                      .map { |name| URI.decode_uri_component(name) }
                                      .uniq
    end
  end
end
