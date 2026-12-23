# frozen_string_literal: true

module OpenStreetMap
  class CompressedRequests
    # Upper bound on the decompressed request body. gzip/deflate can expand by
    # roughly 1000x, so without a limit a tiny upload can make us allocate
    # gigabytes of memory before anything else gets a chance to run. This ceiling
    # sits comfortably above any legitimate API request (the largest changeset
    # uploads are only a few MB) while keeping a hostile body from exhausting
    # memory. If real traffic ever needs more headroom this is a good candidate
    # for a Setting.
    MAX_DECOMPRESSED_SIZE = 90 * 1024 * 1024

    # Decompress in chunks so we can bail out the moment we cross the limit,
    # instead of only finding out after the whole body is already in memory.
    CHUNK_SIZE = 256 * 1024

    class BodyTooLarge < StandardError; end

    def initialize(app)
      @app = app
    end

    def method_handled?(method)
      %w[POST PUT].include? method
    end

    def encoding_handled?(encoding)
      %w[gzip deflate].include? encoding
    end

    def call(env)
      encoding = env.delete("HTTP_CONTENT_ENCODING")

      if method_handled?(env["REQUEST_METHOD"]) && encoding_handled?(encoding)
        begin
          extracted = decode(env[::Rack::RACK_INPUT], encoding)

          env.delete(::Rack::RACK_REQUEST_FORM_ERROR)
          env.delete(::Rack::RACK_REQUEST_FORM_HASH)
          env.delete(::Rack::RACK_REQUEST_FORM_INPUT)
          env.delete(::Rack::RACK_REQUEST_FORM_PAIRS)
          env["CONTENT_LENGTH"] = extracted.bytesize
          env[::Rack::RACK_INPUT] = StringIO.new(extracted)
        rescue Zlib::Error
          response = [422, {}, []]
        rescue BodyTooLarge
          response = [413, {}, []]
        end
      elsif encoding
        response = [415, {}, []]
      end

      response || @app.call(env)
    end

    def decode(input, content_encoding)
      input.rewind

      case content_encoding
      when "gzip" then decode_gzip(input)
      when "deflate" then decode_deflate(input)
      end
    end

    private

    def decode_gzip(input)
      reader = Zlib::GzipReader.new(input)

      read_within_limit { reader.read(CHUNK_SIZE) }
    ensure
      reader&.close
    end

    def decode_deflate(input)
      stream = Zlib::Inflate.new

      output = read_within_limit do
        chunk = input.read(CHUNK_SIZE)
        chunk && stream.inflate(chunk)
      end

      # flush whatever is still buffered inside the inflate stream
      output << stream.finish
      raise BodyTooLarge if output.bytesize > MAX_DECOMPRESSED_SIZE

      output
    ensure
      stream&.close
    end

    # Accumulate the chunks yielded by the block until it returns nil (end of
    # input), raising as soon as the running total exceeds the limit.
    def read_within_limit
      output = "".b

      while (chunk = yield)
        output << chunk
        raise BodyTooLarge if output.bytesize > MAX_DECOMPRESSED_SIZE
      end

      output
    end
  end
end

Rails.configuration.middleware.use OpenStreetMap::CompressedRequests
