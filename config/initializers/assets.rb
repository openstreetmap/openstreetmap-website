# frozen_string_literal: true

# Be sure to restart your server when you modify this file.

# Version of your assets, change this if you want to expire all your assets.
Rails.application.config.assets.version = "1.0"

# Location of manifest file.
Rails.application.config.assets.manifest = Rails.root.join("tmp/manifest.json")

# Add additional assets to the asset load path.
Rails.application.config.assets.paths << Rails.root.join("config")

# Add Yarn node_modules folder to the asset load path.
Rails.application.config.assets.paths << Rails.root.join("node_modules")

# Add iD's dist directory to the asset load path.
Rails.application.config.assets.paths << Rails.root.join("node_modules/@openstreetmap/id/dist")

# Browsers refuse ES modules and module workers without a JavaScript MIME type
Rails.application.config.assets.configure do |env|
  env.register_mime_type "text/javascript", :extensions => [".mjs"], :charset => :unicode
end
