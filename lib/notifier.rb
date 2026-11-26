# frozen_string_literal: true

require 'open3'
require 'json'
require 'rbconfig'
require_relative 'fetcher'

module PokeAlert
  class Notifier
    attr_reader :stats

    def initialize(db, headless: false, default_sync_channels: false)
      @db = db
      @headless = headless
      @default_sync_channels = default_sync_channels
      @sse_mutex = Mutex.new
      @sse_clients = []
      @discord_mutex = Mutex.new
      @last_discord_at = 0.0
      @stats = { discord_sent: 0, discord_failed: 0, telegram_sent: 0, telegram_failed: 0 }
    end

    def register_sse_client(writer)
      @sse_mutex.synchronize { @sse_clients << writer }
    end

    def unregister_sse_client(writer)
      @sse_mutex.synchronize { @sse_clients.delete(writer) }
    end

    def broadcast_sse(event_name, payload)
      data = "event: #{event_name}\ndata: #{payload.to_json}\n\n"
      dead = []
      @sse_mutex.synchronize do
        @sse_clients.each do |w|
          begin
            w.write(data)
            w.flush
          rescue StandardError
            dead << w
          end
        end
        dead.each { |w| @sse_clients.delete(w) }
      end
    end

    def notify_event(event, sync_channels: nil)
      sync = sync_channels.nil? ? @default_sync_channels : sync_channels
      settings = @db.get_settings
      channels = {
        discord: { configured: false, ok: false, error: nil },
        telegram: { configured: false, ok: false, error: nil }
      }

      # 1. Always push live update to connected browser dashboards (SSE)
      broadcast_sse('alert', event)

      # Check if event type should trigger active push notifications
      return channels unless should_notify?(event, settings)

      title = format_title(event)
      subtitle = "#{event['store_name']}#{event['price_chf'] ? " — CHF #{format('%.2f', event['price_chf'].to_f)}" : ''}"
      body = event['product_title'].to_s

      # 2. Native Desktop Notification (macOS Notification Center or Windows taskbar toast)
      if !@headless && settings['macos_notifications'] == 'true'
        send_desktop_notification(title: title, subtitle: subtitle, message: body)
      end

      # 3. Optional Discord Webhook (ENV takes precedence in headless/GitHub Actions mode)
      env_discord = ENV['DISCORD_WEBHOOK_URL'].to_s.strip
      discord_url = env_discord.empty? ? settings['discord_webhook_url'].to_s.strip : env_discord
      if !discord_url.empty?
        channels[:discord][:configured] = true
        if !discord_url.start_with?('https://')
          channels[:discord][:error] = 'URL Webhook invalide (doit commencer par https://)'
        elsif sync
          res = send_discord(discord_url, event, title)
          channels[:discord] = { configured: true, ok: res[:ok], code: res[:code], error: res[:error] }
        else
          Thread.new { send_discord(discord_url, event, title) }
          channels[:discord][:ok] = true
        end
      end

      # 4. Optional Telegram Bot (ENV takes precedence in headless/GitHub Actions mode)
      env_tg_token = ENV['TELEGRAM_BOT_TOKEN'].to_s.strip
      env_tg_chat = ENV['TELEGRAM_CHAT_ID'].to_s.strip
      tg_token = env_tg_token.empty? ? settings['telegram_bot_token'].to_s.strip : env_tg_token
      tg_chat = env_tg_chat.empty? ? settings['telegram_chat_id'].to_s.strip : env_tg_chat
      if !tg_token.empty? && !tg_chat.empty?
        channels[:telegram][:configured] = true
        if sync
          res = send_telegram(tg_token, tg_chat, event, title)
          channels[:telegram] = { configured: true, ok: res[:ok], code: res[:code], error: res[:error] }
        else
          Thread.new { send_telegram(tg_token, tg_chat, event, title) }
          channels[:telegram][:ok] = true
        end
      end

      channels
    end

    def windows?
      RbConfig::CONFIG['host_os'].to_s.match?(/mswin|mingw|cygwin/i)
    end

    def send_desktop_notification(title:, subtitle:, message:)
      if windows?
        send_windows_notification(title: title, subtitle: subtitle, message: message)
      else
        send_macos_notification(title: title, subtitle: subtitle, message: message)
      end
    end

    def send_windows_notification(title:, subtitle:, message:)
      esc = lambda { |s| s.to_s.gsub("'", "''").gsub(/[\r\n]+/, ' ')[0, 180] }
      ps = <<~PS
        Add-Type -AssemblyName System.Windows.Forms;
        $n = New-Object System.Windows.Forms.NotifyIcon;
        $n.Icon = [System.Drawing.SystemIcons]::Information;
        $n.BalloonTipTitle = '#{esc.call(title)}';
        $n.BalloonTipText = '#{esc.call("#{subtitle} — #{message}")}';
        $n.Visible = $true;
        $n.ShowBalloonTip(7000);
        Start-Sleep -Seconds 8;
        $n.Dispose();
      PS
      Thread.new do
        begin
          Open3.capture3('powershell', '-NoProfile', '-WindowStyle', 'Hidden', '-Command', ps)
        rescue StandardError
          nil
        end
      end
    end

    def send_macos_notification(title:, subtitle:, message:)
      esc = lambda { |s| s.to_s.gsub('\\', '\\\\').gsub('"', '\"').gsub(/[\r\n]+/, ' ')[0, 180] }
      script = "display notification \"#{esc.call(message)}\" with title \"#{esc.call(title)}\" subtitle \"#{esc.call(subtitle)}\" sound name \"Glass\""
      Thread.new do
        begin
          Open3.capture3('osascript', '-e', script)
        rescue StandardError
          # Ignore if running in headless environment
        end
      end
    end

    def should_notify?(event, settings)
      # Products explicitly followed by the user ALWAYS trigger high-priority alerts on restock/preorder/price drop!
      if event['matched_keyword'] == 'Produit suivi' && %w[RESTOCK NEW_PRODUCT PREORDER PRICE_DROP].include?(event['event_type'])
        return true
      end

      # Filter check (if FR-only, sealed-only, or anti-scalper MSRP enabled, don't spam OS notifications)
      return false if settings['filter_french_only'] == 'true' && event['language'] != 'FR'
      return false if settings['filter_sealed_only'] == 'true' && event['is_sealed'].to_i != 1
      if settings['filter_anti_scalper'] == 'true' &&
         Classifier.abusive_price?(category: event['category'], price_chf: event['price_chf'], title: event['product_title'])
        return false
      end

      case event['event_type']
      when 'RESTOCK' then settings['notify_restock'] == 'true'
      when 'NEW_PRODUCT' then settings['notify_new_product'] == 'true'
      when 'PREORDER' then settings['notify_preorder'] == 'true'
      when 'PRICE_DROP' then settings['notify_price_drop'] == 'true'
      else false
      end
    end

    def format_title(event)
      prefix = event['matched_keyword'] && !event['matched_keyword'].empty? ? '⭐ PRIORITAIRE — ' : ''
      case event['event_type']
      when 'RESTOCK' then "#{prefix}🔥 RESTOCK Pokémon CH"
      when 'NEW_PRODUCT' then "#{prefix}✨ NOUVEAU Produit Pokémon CH"
      when 'PREORDER' then "#{prefix}📦 PRÉCOMMANDE Pokémon CH"
      when 'PRICE_DROP' then "#{prefix}💸 BAISSE DE PRIX Pokémon CH"
      else 'PokéAlert CH'
      end
    end

    def send_discord(webhook_url, event, title)
      color = case event['event_type']
              when 'RESTOCK' then 0x22C55E
              when 'NEW_PRODUCT' then 0x3B82F6
              when 'PREORDER' then 0xA855F7
              when 'PRICE_DROP' then 0xF59E0B
              else 0xEF4444
              end

      price_txt = event['price_chf'] ? "CHF #{format('%.2f', event['price_chf'].to_f)}" : 'Prix N/A'
      embed_title = "#{title} — #{event['store_name']}"[0, 250]
      prod_url = event['product_url'].to_s.strip
      desc = "**#{event['product_title']}**"
      desc += "\n\n[Ouvrir sur la boutique ↗](#{prod_url})" if prod_url.start_with?('http://', 'https://')

      embed = {
        title: embed_title,
        description: desc[0, 3900],
        color: color,
        fields: [
          { name: 'Prix', value: price_txt, inline: true },
          { name: 'Catégorie', value: (event['category'] || 'TCG').to_s, inline: true },
          { name: 'Langue', value: (event['language'] || 'FR').to_s, inline: true }
        ],
        timestamp: event['created_at']
      }
      img = event['image_url'].to_s.strip
      embed[:thumbnail] = { url: img } if img.start_with?('http://', 'https://')

      # Concise top-level content with @everyone so Discord mobile pushes ping reliably
      push_preview = "@everyone #{title} — #{event['store_name']} : #{event['product_title']} (#{price_txt})"[0, 1900]

      payload = {
        username: 'PokéAlert CH 🇨🇭',
        content: push_preview,
        allowed_mentions: { parse: ['everyone'] },
        embeds: [embed]
      }

      res = @discord_mutex.synchronize do
        # Respect Discord webhook rate limit (~5 requests / 2s) when multiple restocks hit at once
        elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - @last_discord_at
        sleep(0.45 - elapsed) if elapsed < 0.45 && @last_discord_at > 0

        r = Fetcher.post_json(webhook_url, payload)
        if r[:code] == 429
          sleep 1.6
          r = Fetcher.post_json(webhook_url, payload)
        end
        @last_discord_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        r
      end

      if res[:ok]
        @stats[:discord_sent] += 1
      else
        @stats[:discord_failed] += 1
        $stderr.puts "[PokéAlert CH] Erreur Discord webhook : #{res[:error]}"
      end
      res
    end

    def send_telegram(token, chat_id, event, title)
      price_txt = event['price_chf'] ? "CHF #{format('%.2f', event['price_chf'].to_f)}" : 'Prix N/A'
      text = "#{title}\n🏪 #{event['store_name']}\n🎴 #{event['product_title']}\n💰 #{price_txt} (#{event['category']} • #{event['language']})\n🔗 #{event['product_url']}"
      res = Fetcher.post_json("https://api.telegram.org/bot#{token}/sendMessage", {
        chat_id: chat_id,
        text: text,
        disable_web_page_preview: false
      })
      if res[:ok]
        @stats[:telegram_sent] += 1
      else
        @stats[:telegram_failed] += 1
        $stderr.puts "[PokéAlert CH] Erreur Telegram : #{res[:error]}"
      end
      res
    end
  end
end
