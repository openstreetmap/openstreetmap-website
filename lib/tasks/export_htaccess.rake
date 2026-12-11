# frozen_string_literal: true

namespace :export do
  desc "Generate htaccess file for export pages"
  task :htaccess => :environment do
    totp_interval = 1.hour
    totp = ROTP::TOTP.new(Settings.totp_key, :interval => totp_interval.to_i)

    loop do
      token = totp.now
      expires = (Time.now.utc + totp_interval).strftime("%a, %d %b %Y %H:%M:%S GMT")

      File.atomic_write(Rails.public_path.join("export/.htaccess")) do |file|
        file.puts("Header set Set-Cookie '_osm_totp_token=#{token}; domain=#{Settings.totp_domain}; path=/; expires=#{expires}; secure; httponly; samesite=lax'")
      end

      sleep 300
    end
  end
end
