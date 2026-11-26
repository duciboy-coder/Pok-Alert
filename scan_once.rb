#!/usr/bin/env ruby
# frozen_string_literal: true

Encoding.default_external = Encoding::UTF_8
Encoding.default_internal = Encoding::UTF_8

require 'time'
require_relative 'lib/db'
require_relative 'lib/stores_seed'
require_relative 'lib/notifier'
require_relative 'lib/monitor'

root_dir = File.expand_path(__dir__)
db_path = ENV['POKEALERT_DB'] && !ENV['POKEALERT_DB'].empty? ? ENV['POKEALERT_DB'] : File.join(root_dir, 'data', 'pokealert.db')

puts '======================================================'
puts "  PokéAlert CH 🇨🇭 — Scan 24/7 (#{Time.now.utc.iso8601})"
puts "  Base SQLite : #{db_path}"
puts '======================================================'

db = PokeAlert::DB.new(db_path)
db.upsert_stores_batch(PokeAlert::SWISS_STORES)

# Enforce FR-only and sealed-only defaults without ever writing webhook secrets to SQLite
# Anti-scalper is disabled by default (set ENV ANTI_SCALPER=true to enable)
db.update_settings(
  'filter_french_only' => 'true',
  'filter_sealed_only' => 'true',
  'filter_anti_scalper' => ENV['ANTI_SCALPER'] == 'true' ? 'true' : 'false',
  'macos_notifications' => 'false'
)

# Optional comma-separated watchlist keywords from GitHub Variables/Secrets
if ENV['WATCHLIST_KEYWORDS'] && !ENV['WATCHLIST_KEYWORDS'].strip.empty?
  existing_kws = db.get_watchlist.map { |w| w['keyword'].to_s.downcase }
  ENV['WATCHLIST_KEYWORDS'].split(',').map(&:strip).reject(&:empty?).each do |kw|
    next if existing_kws.include?(kw.downcase)

    db.add_watchlist_item(keyword: kw, max_price_chf: nil, category: 'ALL')
    puts "  + Mot-clé Watchlist ajouté : #{kw}"
  end
end

has_discord = !ENV['DISCORD_WEBHOOK_URL'].to_s.strip.empty?
has_telegram = !ENV['TELEGRAM_BOT_TOKEN'].to_s.strip.empty? && !ENV['TELEGRAM_CHAT_ID'].to_s.strip.empty?

if !has_discord && !has_telegram
  puts '⚠️  ATTENTION : Aucun secret DISCORD_WEBHOOK_URL (ni TELEGRAM) détecté dans les variables d’environnement.'
  puts '   Ajoute DISCORD_WEBHOOK_URL dans GitHub > Settings > Secrets and variables > Actions.'
end

notifier = PokeAlert::Notifier.new(db, headless: true, default_sync_channels: true)
monitor = PokeAlert::Monitor.new(db, notifier)

# Optional manual test alert (via GitHub Actions "Run workflow" checkbox)
if ENV['TEST_ALERT'] == 'true'
  puts "\n⚡ Envoi d'une alerte de test sur Discord / Telegram..."
  res = monitor.simulate_restock_event(sync_channels: true)
  ch = res[:channels] || {}
  if ch[:discord] && ch[:discord][:configured]
    if ch[:discord][:ok]
      puts "  ✅ Discord : alerte de test envoyée (HTTP #{ch[:discord][:code]})"
    else
      warn "  ❌ Discord : échec (#{ch[:discord][:error]})"
      exit 1
    end
  else
    warn '  ❌ Discord : DISCORD_WEBHOOK_URL non configuré dans les Secrets GitHub !'
    exit 1
  end
end

# Check if this is the initial baseline run (before any store has been baselined)
stores_before = db.get_stores
baselined_before = stores_before.count { |s| s['baseline_done'].to_i == 1 }
is_first_baseline = baselined_before == 0

last_event_id_before = (db.query_one('SELECT MAX(id) AS max_id FROM events') || {})['max_id'].to_i

started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
puts "\n🔍 Scan des #{stores_before.count { |s| s['enabled'].to_i == 1 }} magasins suisses en cours..."
monitor.scan_all_stores
elapsed = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at).round(1)

stores_after = db.get_stores
ok_cnt = stores_after.count { |s| s['status'] == 'ok' }
blocked_cnt = stores_after.count { |s| s['status'] == 'blocked' }
err_cnt = stores_after.count { |s| s['status'] == 'error' }
stats = db.get_stats
new_events = db.get_events(limit: 100, since_id: last_event_id_before)

puts "\n📊 Résumé du scan (#{elapsed}s) :"
puts "  • Magasins OK : #{ok_cnt} | Anti-bot : #{blocked_cnt} | Erreurs : #{err_cnt}"
puts "  • Produits FR scellés suivis : #{stats['total_products']} (#{stats['in_stock_products']} en stock)"
puts "  • Nouveaux événements détectés : #{new_events.length}"
puts "  • Alertes Discord envoyées : #{notifier.stats[:discord_sent]} (échecs : #{notifier.stats[:discord_failed]})"

if new_events.any?
  puts "\n🔔 Détail des événements :"
  new_events.first(20).each do |ev|
    price = ev['price_chf'] ? "CHF #{format('%.2f', ev['price_chf'].to_f)}" : 'Prix N/A'
    puts "  - [#{ev['event_type']}] #{ev['store_name']} : #{ev['product_title']} (#{price})"
  end
end

if is_first_baseline
  puts "\n✅ Initialisation terminée ! La base de référence des stocks suisses est prête."
  puts '   Les alertes Discord partiront automatiquement dès le prochain restock / nouveauté !'
  if has_discord && ENV['TEST_ALERT'] != 'true'
    PokeAlert::Fetcher.post_json(ENV['DISCORD_WEBHOOK_URL'].to_s.strip, {
      username: 'PokéAlert CH 🇨🇭',
      content: "✅ **PokéAlert CH 24/7 est maintenant actif sur GitHub !** (#{ok_cnt} magasins suisses scannés, #{stats['in_stock_products']} produits FR en stock indexés). Tu recevras une alerte dès le prochain restock ou nouveau produit."
    })
  end
end

# Flush SQLite WAL into main db file before GitHub Actions saves cache
db.execute('PRAGMA wal_checkpoint(TRUNCATE);')
puts "\n💾 Base SQLite synchronisée avec succès."
