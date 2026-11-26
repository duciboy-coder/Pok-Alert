#!/usr/bin/env ruby
# frozen_string_literal: true

Encoding.default_external = Encoding::UTF_8
Encoding.default_internal = Encoding::UTF_8
ENV['POKEALERT_TEST'] = '1'

require 'json'
require 'tmpdir'
require 'fileutils'
require 'ostruct'

require_relative '../lib/db'
require_relative '../lib/classifier'
require_relative '../lib/scrapers'
require_relative '../lib/notifier'
require_relative '../lib/monitor'
require_relative '../server'

$passed = 0
$failed = 0

def assert(condition, msg)
  if condition
    $passed += 1
    puts "  ✓ #{msg}"
  else
    $failed += 1
    puts "  ✗ FAIL: #{msg}"
  end
end

puts '=== 1. Tests Classifier Pokémon TCG FR ==='
c1 = PokeAlert::Classifier.classify(title: "Coffret Dresseur d'Élite (ETB) Évolutions Prismatiques FR", default_french: true)
assert(c1[:category] == 'ETB', 'Détecte catégorie ETB')
assert(c1[:language] == 'FR', 'Détecte langue FR')
assert(c1[:is_sealed] == true, 'Détecte produit scellé')
assert(c1[:set_name] == 'EV8.5 Évolutions Prismatiques', 'Détecte extension Évolutions Prismatiques')

c2 = PokeAlert::Classifier.classify(title: 'Pokémon Display 36 Boosters Étincelles Déferlantes [FR] - Précommande', default_french: true)
assert(c2[:category] == 'Display', 'Détecte Display')
assert(c2[:is_preorder] == true, 'Détecte Précommande')
assert(c2[:language] == 'FR', 'Détecte langue FR pour Display')
assert(c2[:set_name] == 'EV08 Étincelles Déferlantes', 'Détecte extension Étincelles Déferlantes')

c3 = PokeAlert::Classifier.classify(title: 'Pokemon Surging Sparks Elite Trainer Box (EN)', default_french: true)
assert(c3[:language] == 'EN', 'Détecte langue EN même sur shop FR')

c4 = PokeAlert::Classifier.classify(title: 'Dracaufeu ex 199/165 PSA 10 FR', default_french: true)
assert(c4[:is_sealed] == false, 'Exclut les cartes gradées/à l’unité du mode scellé')

c5 = PokeAlert::Classifier.classify(title: 'Sleeves Protège-cartes Pokémon Pikachu x65', default_french: true)
assert(c5[:is_sealed] == false, 'Exclut les sleeves/accessoires du mode scellé')

assert(PokeAlert::Classifier.pokemon_tcg?('Coffret Pokémon 151 Booster Bundle FR') == true, 'Reconnaît un produit Pokémon TCG')
assert(PokeAlert::Classifier.pokemon_tcg?('One Piece Display OP-09 FR') == false, 'Ignore les produits One Piece TCG')

c6 = PokeAlert::Classifier.classify(title: 'ETB Pokémon ME06 Règne Delta FR', default_french: true)
assert(c6[:set_name] == 'ME06 Règne Delta', 'Détecte série ME06 Règne Delta (bloc Méga-Évolutions)')

c7 = PokeAlert::Classifier.classify(title: 'Coffret Ultra-Premium Pokémon 30 ans Anniversaire FR', default_french: true)
assert(c7[:set_name] == 'ME05.5 30ᵉ Anniversaire', 'Détecte série ME05.5 30ᵉ Anniversaire')

c8 = PokeAlert::Classifier.classify(title: 'Display Pokémon Zénith Suprême FR', default_french: true)
assert(c8[:set_name].nil?, 'Ignore les anciens blocs hors Méga-Évolutions et Écarlate et Violet')

c9 = PokeAlert::Classifier.classify(title: 'Pokémon : Règne Delta Display IT', default_french: true)
assert(c9[:language] == 'IT', 'Détecte IT (italien) même sur shop francophone avec nom de série FR')

c10 = PokeAlert::Classifier.classify(title: 'Pokémon : Règne Delta ETB ALL', default_french: true)
assert(c10[:language] == 'DE', 'Détecte ALL (allemand) même sur shop francophone')

c11 = PokeAlert::Classifier.classify(title: 'Pokémon – cbb7C – Gem Pack Vol.7 – Booster', default_french: true)
assert(c11[:language] == 'CN', 'Détecte Gem Pack / cbb7C comme chinois (CN)')

c12 = PokeAlert::Classifier.classify(title: 'Pokemon TCG - Boosters 13.0 Slim Black - (version chinoise)', default_french: true)
assert(c12[:language] == 'CN', 'Détecte "version chinoise" comme CN')

c13 = PokeAlert::Classifier.classify(title: 'Treasurewise : Protection Acrylic Display Pokémon', default_french: true)
assert(c13[:is_sealed] == false, 'Exclut les boîtes de protection acrylique du mode scellé')

puts "\n=== 2. Tests End-to-End (Mock Shopify + WooCommerce + JSON-LD + Diff Engine) ==="

$mock_state = {
  shopify_products: [
    {
      'id' => 1001,
      'title' => "Coffret Dresseur d'Élite Évolutions Prismatiques FR",
      'handle' => 'etb-evolutions-prismatiques-fr',
      'product_type' => 'Pokemon',
      'tags' => ['pokemon', 'fr', 'etb'],
      'images' => [{ 'src' => 'https://mock-shopify.ch/etb.jpg' }],
      'variants' => [{ 'id' => 1, 'price' => '64.90', 'available' => false }]
    },
    {
      'id' => 1002,
      'title' => 'Booster Bundle Pokémon 151 FR',
      'handle' => 'bundle-151-fr',
      'product_type' => 'Pokemon',
      'tags' => ['pokemon', 'fr'],
      'images' => [{ 'src' => 'https://mock-shopify.ch/bundle.jpg' }],
      'variants' => [{ 'id' => 2, 'price' => '49.90', 'available' => true }]
    }
  ],
  woo_products: [
    {
      'id' => 2001,
      'name' => 'Display 36 Boosters Pokémon Couronne Stellaire FR',
      'permalink' => 'https://mock-woo.ch/produit/display-couronne-stellaire-fr/',
      'is_in_stock' => true,
      'is_purchasable' => true,
      'prices' => { 'price' => '18990', 'regular_price' => '19990', 'currency_minor_unit' => 2 },
      'images' => [{ 'src' => 'https://mock-woo.ch/display.jpg' }],
      'categories' => [{ 'name' => 'Pokemon TCG' }],
      'tags' => [{ 'name' => 'FR' }]
    }
  ],
  html_in_stock: false
}

# Stub Fetcher.get for deterministic offline testing
PokeAlert::Fetcher.singleton_class.class_eval do
  alias_method :orig_get, :get
  def get(url, **_opts)
    if url.include?('mock-shopify.ch/products.json')
      { ok: true, code: 200, blocked: false, body: { products: $mock_state[:shopify_products] }.to_json }
    elsif url.include?('mock-woo.ch/wp-json/wc/store/v1/products')
      { ok: true, code: 200, blocked: false, body: $mock_state[:woo_products].to_json }
    elsif url.include?('mock-retailer.ch/retailer-page')
      avail = $mock_state[:html_in_stock] ? 'https://schema.org/InStock' : 'https://schema.org/OutOfStock'
      html = <<~HTML
        <html><head>
          <script type="application/ld+json">
          {
            "@context": "https://schema.org",
            "@type": "Product",
            "name": "Coffret Pokémon Aventures Ensemble FR",
            "url": "https://mock-retailer.ch/retailer-page",
            "offers": {
              "@type": "Offer",
              "price": "34.90",
              "priceCurrency": "CHF",
              "availability": "#{avail}"
            }
          }
          </script>
        </head><body>Mock Swiss Retailer</body></html>
      HTML
      { ok: true, code: 200, blocked: false, body: html }
    elsif url.include?('mock-blocked.ch')
      { ok: false, code: 403, blocked: true, body: 'Attention Required Cloudflare', error: 'Protection anti-bot (HTTP 403)' }
    else
      { ok: false, code: 404, blocked: false, body: '', error: 'HTTP 404' }
    end
  end
end

Dir.mktmpdir do |tmpdir|
  db_path = File.join(tmpdir, 'test.db')
  db = PokeAlert::DB.new(db_path)
  db.update_settings('macos_notifications' => 'false', 'notify_price_drop' => 'true')

  db.upsert_store(
    id: 'mock-shopify',
    name: 'Mock Shopify CH',
    url: 'https://mock-shopify.ch',
    scan_url: 'https://mock-shopify.ch',
    store_type: 'independant',
    canton: 'Genève (GE)',
    adapter: 'auto',
    default_french: true
  )
  db.upsert_store(
    id: 'mock-woo',
    name: 'Mock Woo CH',
    url: 'https://mock-woo.ch',
    scan_url: 'https://mock-woo.ch',
    store_type: 'independant',
    canton: 'Vaud (VD)',
    adapter: 'auto',
    default_french: true
  )
  db.upsert_store(
    id: 'mock-retailer',
    name: 'Mock Grande Enseigne CH',
    url: 'https://mock-retailer.ch',
    scan_url: 'https://mock-retailer.ch/retailer-page',
    store_type: 'grande_enseigne',
    canton: 'National (CH)',
    adapter: 'html',
    default_french: true
  )
  db.upsert_store(
    id: 'mock-blocked',
    name: 'Mock Cloudflare CH',
    url: 'https://mock-blocked.ch',
    scan_url: 'https://mock-blocked.ch',
    store_type: 'grande_enseigne',
    canton: 'National (CH)',
    adapter: 'html',
    default_french: true
  )

  notifier = PokeAlert::Notifier.new(db)
  monitor = PokeAlert::Monitor.new(db, notifier)

  # --- SCAN 1: BASELINE ---
  r1 = monitor.scan_single_store('mock-shopify')
  r2 = monitor.scan_single_store('mock-woo')
  r3 = monitor.scan_single_store('mock-retailer')
  r4 = monitor.scan_single_store('mock-blocked')

  assert(r1[:ok] && r1[:adapter] == 'shopify' && r1[:products_count] == 2, 'Auto-détecte Shopify et indexe 2 produits')
  assert(r2[:ok] && r2[:adapter] == 'woocommerce' && r2[:products_count] == 1, 'Auto-détecte WooCommerce et indexe 1 Display (CHF 189.90)')
  assert(r3[:ok] && r3[:adapter] == 'html' && r3[:products_count] == 1, 'Scrape JSON-LD Grande Enseigne (1 produit)')
  assert(!r4[:ok] && r4[:status] == 'blocked', 'Détecte proprement les sites protégés anti-bot (status=blocked)')
  assert(db.get_events.empty?, 'Scan initial (baseline) ne génère pas de faux spam d’alertes')

  # --- MUTATE MOCK STORES ---
  $mock_state[:shopify_products][0]['variants'][0]['available'] = true
  $mock_state[:shopify_products][1]['variants'][0]['price'] = '39.90'
  $mock_state[:shopify_products] << {
    'id' => 1003,
    'title' => 'Coffret Pokémon Rivalités Destinées FR — Précommande',
    'handle' => 'coffret-rivalites-destinees-fr',
    'product_type' => 'Pokemon',
    'tags' => ['pokemon', 'fr'],
    'images' => [],
    'variants' => [{ 'id' => 3, 'price' => '29.90', 'available' => true }]
  }
  $mock_state[:shopify_products] << {
    'id' => 1004,
    'title' => 'Tripack Pokémon Étincelles Déferlantes FR',
    'handle' => 'tripack-etincelles-fr',
    'product_type' => 'Pokemon',
    'tags' => ['pokemon', 'fr'],
    'images' => [],
    'variants' => [{ 'id' => 4, 'price' => '16.90', 'available' => true }]
  }
  $mock_state[:woo_products][0]['is_in_stock'] = false
  $mock_state[:html_in_stock] = true

  # --- SCAN 2: DIFF DETECTION ---
  monitor.scan_single_store('mock-shopify')
  monitor.scan_single_store('mock-woo')
  monitor.scan_single_store('mock-retailer')

  events = db.get_events(limit: 50)
  types = events.map { |e| e['event_type'] }

  assert(types.count('RESTOCK') == 2, "Détecte 2 RESTOCK (Shopify + Grande Enseigne) [trouvé: #{types.count('RESTOCK')}]")
  assert(types.include?('NEW_PRODUCT'), 'Détecte NOUVEAU PRODUIT (Tripack FR)')
  assert(types.include?('PREORDER'), 'Détecte nouvelle PRÉCOMMANDE')
  assert(types.include?('PRICE_DROP'), 'Détecte BAISSE DE PRIX ≥ 5%')
  assert(types.include?('OUT_OF_STOCK'), 'Enregistre la RUPTURE DE STOCK dans l’historique')

  etb_restock = events.find { |e| e['event_type'] == 'RESTOCK' && e['store_id'] == 'mock-shopify' }
  assert(etb_restock && !etb_restock['matched_keyword'].to_s.empty?, "Match Watchlist prioritaire détecté (#{etb_restock && etb_restock['matched_keyword']})")

  puts "\n=== 3. Tests AppServer API Handlers (in-process) ==="
  app = PokeAlert::AppServer.new(port: 4598, db_path: db_path, auto_start_monitor: false)

  call_api = lambda do |method, path, query: '', body: nil|
    req = OpenStruct.new(request_method: method, path: "/api#{path}", query_string: query, body: body ? body.to_json : nil)
    headers = {}
    res = OpenStruct.new(status: 200, body: '')
    res.define_singleton_method(:[]=) { |k, v| headers[k] = v }
    app.send(:handle_api, req, res)
    [res.status, JSON.parse(res.body)]
  end

  st, health = call_api.call('GET', '/health')
  assert(st == 200 && health['ok'] == true, 'GET /api/health répond 200 OK')

  st, ov = call_api.call('GET', '/overview')
  assert(st == 200 && ov['stats']['total_stores'] >= 24, "GET /api/overview retourne les magasins suisses (#{ov['stats']['total_stores']})")

  st, prods = call_api.call('GET', '/products', query: 'stock=in_stock&language=FR')
  assert(st == 200 && prods['products'].length == 5, "GET /api/products filtre en stock FR (#{prods['products'].length} produits)")

  st, ev_prods = call_api.call('GET', '/products', query: 'stock=in_stock&language=FR&set_name=BLOCK_EV&sort=set')
  assert(st == 200 && ev_prods['products'].length == 5 && ev_prods['products'].first['set_name'] == 'EV10 Rivalités Destinées', 'Tri par série (sort=set) + filtre BLOCK_EV ordonne EV10 en premier')

  st, created = call_api.call('POST', '/stores', body: { name: 'Shop Test Valais', url: 'https://shop-valais.ch', store_type: 'independant', canton: 'Valais (VS)', scan_now: false })
  assert(st == 201 && created['ok'] == true && created['store']['name'] == 'Shop Test Valais', 'POST /api/stores crée un magasin personnalisé')

  st, wl = call_api.call('POST', '/watchlist', body: { keyword: 'Noctali', max_price_chf: 75, category: 'ETB' })
  assert(st == 201 && wl['ok'] == true && wl['item']['keyword'] == 'Noctali', 'POST /api/watchlist ajoute un mot-clé prioritaire')

  st, sim = call_api.call('POST', '/test-notification')
  assert(st == 200 && sim['ok'] == true && sim['event']['event_type'] == 'RESTOCK', 'POST /api/test-notification crée une alerte de simulation')

  puts "\n=== 4. Tests anti-faux-positifs stock (WooCommerce / Shopify / HTML / Produits disparus) ==="
  woo_backorder = { 'is_in_stock' => true, 'is_purchasable' => true, 'is_on_backorder' => true, 'stock_availability' => { 'class' => 'available-on-backorder', 'text' => 'En réapprovisionnement' } }
  assert(PokeAlert::Scrapers.woo_item_truly_in_stock?(woo_backorder, false) == false, 'WooCommerce backorder (non préco) exclu du stock')

  woo_readmore = { 'is_in_stock' => true, 'is_purchasable' => true, 'is_on_backorder' => false, 'add_to_cart' => { 'text' => 'Lire la suite', 'maximum' => 1 } }
  assert(PokeAlert::Scrapers.woo_item_truly_in_stock?(woo_readmore, false) == false, 'WooCommerce bouton "Lire la suite" exclu du stock')

  woo_zero = { 'is_in_stock' => true, 'is_purchasable' => true, 'is_on_backorder' => false, 'add_to_cart' => { 'text' => 'Ajouter au panier', 'maximum' => 0 } }
  assert(PokeAlert::Scrapers.woo_item_truly_in_stock?(woo_zero, false) == false, 'WooCommerce maximum=0 exclu du stock')

  fnac_oos_html = '<html><body><link itemprop="availability" href="https://schema.org/OutOfStock" /><button>En stock</button></body></html>'
  parsed_fnac = PokeAlert::Scrapers.extract_page_stock_status(fnac_oos_html, 'https://www.fr.fnac.ch')
  assert(parsed_fnac[:in_stock] == false, 'HTML page avec schema.org/OutOfStock marquée hors stock même si "En stock" apparaît ailleurs')

  mana_in_html = '<html><body><link itemprop="availability" href="https://schema.org/InStock" /><meta property="product:price:amount" content="5.90" /></body></html>'
  parsed_mana = PokeAlert::Scrapers.extract_page_stock_status(mana_in_html, 'https://themanashop.ch')
  assert(parsed_mana[:in_stock] == true && parsed_mana[:price_chf] == 5.9, 'HTML page avec schema.org/InStock confirmée en stock avec prix exact')

  # Disappeared product test: remove product 1004 from Shopify catalog and rescan
  $mock_state[:shopify_products].reject! { |p| p['id'] == 1004 }
  monitor.scan_single_store('mock-shopify')
  p1004 = db.query_one("SELECT in_stock FROM products WHERE id = 'mock-shopify::1004'")
  assert(p1004 && p1004['in_stock'].to_i == 0, 'Produit disparu du catalogue automatiquement passé en rupture (in_stock=0)')

  # Transient Shopify failure (429) must NOT downgrade detected_adapter to html or wipe stock!
  prev_shopify_list = $mock_state[:shopify_products]
  $mock_state[:shopify_products] = []
  res_fail = monitor.scan_single_store('mock-shopify')
  st_after = db.get_store('mock-shopify')
  p1001_after = db.query_one("SELECT in_stock FROM products WHERE id = 'mock-shopify::1001'")
  $mock_state[:shopify_products] = prev_shopify_list
  assert(!res_fail[:ok] && st_after['detected_adapter'] == 'shopify' && p1001_after['in_stock'].to_i == 1, 'Erreur transitoire Shopify ne bascule jamais en HTML et préserve le stock existant')

  assert(PokeAlert::Classifier.abusive_price?(category: 'ETB', price_chf: 139.0) == true, 'Anti-scalper bloque ETB à 139 CHF')
  assert(PokeAlert::Classifier.abusive_price?(category: 'ETB', price_chf: 69.90) == false, 'Anti-scalper autorise ETB au MSRP (69.90 CHF)')
  assert(PokeAlert::Classifier.abusive_price?(category: 'Bundle', price_chf: 89.90) == true, 'Anti-scalper bloque Bundle à 89.90 CHF')
  assert(PokeAlert::Classifier.abusive_price?(category: 'Coffret', price_chf: 189.0, title: 'Coffret Ultra-Premium Collection 30 ans') == false, 'Anti-scalper autorise UPC à 189 CHF (plafond 220 CHF)')

  puts "\n=== 5. Tests Prix par booster, Badge MSRP & Comparateur inter-magasins ==="
  ev_etb = PokeAlert::Classifier.msrp_evaluation(category: 'ETB', price_chf: 64.90, title: 'ETB ME06 Règne Delta FR', language: 'FR')
  assert(ev_etb[:tier] == 'msrp' && ev_etb[:booster_count] == 9 && ev_etb[:price_per_booster] == 7.21, 'ETB 64.90 CHF -> Prix MSRP + 7.21 CHF/booster (9)')

  ev_disp = PokeAlert::Classifier.msrp_evaluation(category: 'Display', price_chf: 199.80, title: 'Display 36 Boosters ME06 FR', language: 'FR')
  assert(ev_disp[:tier] == 'msrp' && ev_disp[:booster_count] == 36 && ev_disp[:price_per_booster] == 5.55, 'Display 199.80 CHF -> Prix MSRP + 5.55 CHF/booster (36)')

  ev_high = PokeAlert::Classifier.msrp_evaluation(category: 'ETB', price_chf: 129.0, title: 'ETB EV8.5 FR', language: 'FR')
  assert(ev_high[:tier] == 'high', 'ETB 129 CHF -> badge Au-dessus MSRP')

  # Add a cheaper competing ETB Évolutions Prismatiques FR on mock-woo to test cross-store comparison
  db.save_products_batch([{
    id: 'mock-woo::9999',
    store_id: 'mock-woo',
    external_id: '9999',
    title: 'ETB Évolutions Prismatiques FR',
    url: 'https://mock-woo.ch/etb-prismatic',
    image_url: nil,
    price_chf: 59.90,
    compare_at_price: nil,
    in_stock: 1,
    is_preorder: 0,
    category: 'ETB',
    language: 'FR',
    is_sealed: 1,
    set_name: 'EV8.5 Évolutions Prismatiques',
    first_seen_at: Time.now.utc.iso8601,
    last_seen_at: Time.now.utc.iso8601,
    last_restocked_at: nil
  }])
  st, cmp = call_api.call('GET', "/products/#{CGI.escape('mock-shopify::1001')}/compare")
  assert(st == 200 && cmp['matches'].length == 2, "GET /api/products/:id/compare trouve les 2 magasins (#{cmp['matches'] && cmp['matches'].length})")
  assert(cmp['matches'].first['store_id'] == 'mock-woo' && cmp['matches'].first['is_best_price'] == true, 'Comparateur classe le moins cher (CHF 59.90) en Meilleur prix')
  assert(cmp['summary']['savings_chf'] == 5.0, "Comparateur calcule l'économie exacte (CHF #{cmp['summary']['savings_chf']})")

  puts "\n=== 6. Tests Suivre ce produit & Calendrier des sorties FR ==="
  c_me7 = PokeAlert::Classifier.classify(title: 'ETB Pokémon ME07 Poings Fluides FR - Précommande', default_french: true)
  assert(c_me7[:set_name] == 'ME07 Poings Fluides' && c_me7[:is_preorder] == true, 'Détecte série ME07 Poings Fluides + Précommande')

  st, f_add = call_api.call('POST', "/products/#{CGI.escape('mock-shopify::1001')}/follow", body: {})
  assert(st == 200 && f_add['ok'] == true, 'POST /api/products/:id/follow active le suivi individuel')

  st, f_list = call_api.call('GET', '/followed')
  assert(st == 200 && f_list['followed'].length == 1, 'GET /api/followed retourne le produit suivi')

  st, f_prods = call_api.call('GET', '/products', query: 'stock=ALL&followed_only=true')
  assert(st == 200 && f_prods['products'].length == 1 && f_prods['products'].first['is_followed'] == true, 'GET /api/products?followed_only=true filtre uniquement les suivis')

  st, f_del = call_api.call('DELETE', "/products/#{CGI.escape('mock-shopify::1001')}/follow")
  assert(st == 200 && f_del['ok'] == true, 'DELETE /api/products/:id/follow retire le suivi')

  st, cal = call_api.call('GET', '/calendar')
  assert(st == 200 && cal['releases'].length >= 10, "GET /api/calendar retourne les sorties officielles FR (#{cal['releases'].length})")
  me7_cal = cal['releases'].find { |r| r['code'] == 'ME07' && r['kind'] == 'extension' }
  assert(me7_cal && me7_cal['is_upcoming'] == true && me7_cal['release_date'] == '2027-02-06', 'Calendrier inclut ME07 Poings Fluides (06/02/2027) à venir')

  puts "\n=== 7. Tests Regroupement canonique (ETB / Display / Bundle unifiés) ==="
  g1 = PokeAlert::Classifier.canonical_info({ 'title' => 'Pokemon - ME06 Règne Delta - Elite Trainer Box (FR)', 'category' => 'ETB', 'set_name' => 'ME06 Règne Delta' })
  g2 = PokeAlert::Classifier.canonical_info({ 'title' => "ETB Pokémon Coffret Dresseur d'Élite ME06 Règne Delta", 'category' => 'ETB', 'set_name' => 'ME06 Règne Delta' })
  assert(g1[:key] == g2[:key] && g1[:title] == "Coffret Dresseur d'Élite (ETB) — ME06 Règne Delta", 'Unifie "Elite Trainer Box" et "Coffret Dresseur d’Élite" sous un même nom et clé')

  st, grp = call_api.call('GET', '/products', query: 'stock=in_stock&grouped=true')
  etb_grp = grp['products'].find { |p| p['category'] == 'ETB' && p['set_name'] == 'EV8.5 Évolutions Prismatiques' }
  assert(st == 200 && etb_grp && etb_grp['stores_total'] == 2 && etb_grp['price_chf'] == 59.9, 'GET /api/products?grouped=true regroupe les 2 ETB en 1 seule carte dès CHF 59.90')

  ps_html = <<~HTML
    <html><body>
      <script>
        var taxRate = 8.1;
        var productBasePriceTaxIncl = 99.9;
        var combinations = {
          "1": {"attributes_values": {"1": "Italien"}, "price": -9.250694, "quantity": 5, "specific_price": false},
          "2": {"attributes_values": {"1": "Français"}, "price": 9.250694, "quantity": 2, "specific_price": false}
        };
      </script>
    </body></html>
  HTML
  ps_res = PokeAlert::Scrapers.extract_page_stock_status(ps_html, 'https://themanashop.ch')
  assert(ps_res[:language_override] == 'FR' && ps_res[:in_stock] == true && ps_res[:price_chf] == 109.9, "PrestaShop lit le vrai prix Français (CHF #{ps_res[:price_chf]}) au lieu du prix Italien (89.90)")

  ps_oos_html = ps_html.sub('"quantity": 2', '"quantity": 0')
  ps_oos = PokeAlert::Scrapers.extract_page_stock_status(ps_oos_html, 'https://themanashop.ch')
  assert(ps_oos[:in_stock] == false, 'PrestaShop marque rupture si seul Italien est en stock et Français qty=0')

  st, me7_all = call_api.call('GET', '/products', query: "stock=ALL&set_name=#{CGI.escape('ME07 Poings Fluides')}&grouped=true")
  assert(st == 200 && me7_all['products'].length == 6 && me7_all['products'].all? { |p| p['is_placeholder'] == true && p['in_stock'] == 0 }, 'Série sans stock (ME07) affiche les 6 items de référence grisés')

  st, ev85_all = call_api.call('GET', '/products', query: "stock=ALL&set_name=#{CGI.escape('EV8.5 Évolutions Prismatiques')}&grouped=true")
  etbs_85 = ev85_all['products'].select { |p| p['category'] == 'ETB' }
  assert(st == 200 && etbs_85.length == 1 && etbs_85.first['in_stock'] == 1 && etbs_85.first['is_placeholder'] == false, 'Quand un item est en stock (ETB EV8.5), il remplace la carte grisée sans doublon')

  # Discord webhook payload & channel reporting test (mocked post_json)
  captured_discord = nil
  orig_post_json = PokeAlert::Fetcher.method(:post_json)
  PokeAlert::Fetcher.define_singleton_method(:post_json) do |url, payload, **_opts|
    captured_discord = { url: url, payload: payload }
    { ok: true, code: 204, body: '', error: nil }
  end
  begin
    call_api.call('PUT', '/settings', body: { discord_webhook_url: 'https://discord.com/api/webhooks/123/test-token' })
    st_d, sim_d = call_api.call('POST', '/test-notification')
    assert(st_d == 200 && sim_d['channels'] && sim_d['channels']['discord']['ok'] == true, 'POST /api/test-notification confirme la livraison Discord dans channels.discord.ok')
    assert(captured_discord && captured_discord[:payload][:content].start_with?('@everyone ') && captured_discord[:payload][:content].include?('CHF 64.90') && captured_discord[:payload][:allowed_mentions] == { parse: ['everyone'] } && captured_discord[:payload][:embeds].first[:title].include?('Poké-Swiss'), 'Webhook Discord inclut @everyone + allowed_mentions + aperçu push + embed complet')

    # Headless GitHub Actions mode: ENV DISCORD_WEBHOOK_URL overrides DB without saving secret to SQLite
    captured_discord = nil
    ENV['DISCORD_WEBHOOK_URL'] = 'https://discord.com/api/webhooks/999/env-secret'
    headless_notifier = PokeAlert::Notifier.new(db, headless: true, default_sync_channels: true)
    ch_env = headless_notifier.notify_event(sim_d['event'])
    assert(ch_env[:discord][:ok] == true && captured_discord[:url].include?('/999/env-secret'), 'Mode GitHub Actions lit DISCORD_WEBHOOK_URL depuis ENV de façon synchrone')
  ensure
    ENV.delete('DISCORD_WEBHOOK_URL')
    PokeAlert::Fetcher.define_singleton_method(:post_json, orig_post_json)
  end

  assert(File.exist?(File.expand_path('../scan_once.rb', __dir__)), 'Script headless scan_once.rb présent')
  assert(File.exist?(File.expand_path('../.github/workflows/pokealert-bot.yml', __dir__)), 'Workflow GitHub Actions pokealert-bot.yml présent')

  public_dir = File.expand_path('../public', __dir__)
  assert(File.exist?(File.join(public_dir, 'index.html')) && File.read(File.join(public_dir, 'index.html')).include?('PokéAlert'), 'Frontend index.html présent et valide')
  assert(File.exist?(File.join(public_dir, 'styles.css')) && File.exist?(File.join(public_dir, 'app.js')), 'Frontend styles.css et app.js présents')
end

puts "\n======================================================"
puts "Résultat : #{$passed} réussis, #{$failed} échecs"
puts '======================================================'
exit($failed == 0 ? 0 : 1)
