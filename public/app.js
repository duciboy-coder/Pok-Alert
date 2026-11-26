(() => {
  'use strict';

  const state = {
    activeTab: 'feed',
    settings: {},
    sets: [],
    stores: [],
    events: [],
    products: [],
    watchlist: [],
    followed: [],
    calendar: [],
    feedFilterType: 'ALL',
    lastEventId: 0,
    sse: null,
    monitor: {},
    compareProductId: null,
    compareData: null
  };

  // --- HELPERS ---
  const $ = (id) => document.getElementById(id);

  function escapeHtml(str) {
    return String(str == null ? '' : str)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function formatCHF(val) {
    if (val === null || val === undefined || isNaN(Number(val))) return 'Prix N/A';
    return `CHF ${Number(val).toFixed(2)}`;
  }

  function timeAgo(iso) {
    if (!iso) return 'Jamais';
    const diffSec = Math.max(0, Math.floor((Date.now() - new Date(iso).getTime()) / 1000));
    if (diffSec < 15) return "À l'instant";
    if (diffSec < 60) return `Il y a ${diffSec} s`;
    const mins = Math.floor(diffSec / 60);
    if (mins < 60) return `Il y a ${mins} min`;
    const hrs = Math.floor(mins / 60);
    if (hrs < 24) return `Il y a ${hrs} h`;
    const days = Math.floor(hrs / 24);
    return `Il y a ${days} j`;
  }

  function categoryIcon(cat) {
    switch (cat) {
      case 'ETB': return '📦';
      case 'Display': return '🗃️';
      case 'Bundle': return '🎁';
      case 'Coffret': return '✨';
      case 'Tin': return '🥫';
      case 'Booster': return '🃏';
      case 'Deck': return '⚔️';
      default: return '🎴';
    }
  }

  function msrpBadgeHtml(item) {
    if (!item || !item.msrp_tier || !item.msrp_label) return '';
    const icon = item.msrp_tier === 'msrp' ? '🟢' : (item.msrp_tier === 'fair' ? '🟡' : '🔴');
    const cls = item.msrp_tier === 'msrp' ? 'pill-msrp' : (item.msrp_tier === 'fair' ? 'pill-fair' : 'pill-high');
    const tip = item.msrp_ref ? `Référence MSRP Suisse : ${item.msrp_ref}` : '';
    return `<span class="pill ${cls}" title="${escapeHtml(tip)}">${icon} ${escapeHtml(item.msrp_label)}</span>`;
  }

  function boosterPriceHtml(item) {
    if (!item || !item.price_per_booster || !item.booster_count) return '';
    return `<div class="price-per-booster">CHF ${Number(item.price_per_booster).toFixed(2)} / booster (${item.booster_count})</div>`;
  }

  function eventMeta(type) {
    switch (type) {
      case 'RESTOCK': return { label: '🔥 RESTOCK', cls: 'pill-restock' };
      case 'NEW_PRODUCT': return { label: '✨ NOUVEAU PRODUIT', cls: 'pill-new' };
      case 'PREORDER': return { label: '📦 PRÉCOMMANDE', cls: 'pill-preorder' };
      case 'PRICE_DROP': return { label: '💸 BAISSE DE PRIX', cls: 'pill-drop' };
      case 'OUT_OF_STOCK': return { label: 'Rupture de stock', cls: 'pill-oos' };
      default: return { label: type, cls: 'pill-cat' };
    }
  }

  function showConnectionBanner(htmlMsg) {
    const b = $('connectionBanner');
    if (!b) return;
    if (!htmlMsg) {
      b.classList.add('hidden');
      b.innerHTML = '';
    } else {
      b.innerHTML = htmlMsg;
      b.classList.remove('hidden');
    }
  }

  async function api(path, options = {}) {
    if (window.location.protocol === 'file:') {
      const msg = "Vous avez ouvert index.html directement. Fermez cet onglet et lancez start-windows.bat (Windows) ou start.command (Mac).";
      showConnectionBanner(`<strong>⚠️ Mauvaise méthode de lancement :</strong> ${escapeHtml(msg)}`);
      throw new Error(msg);
    }
    let res;
    try {
      res = await fetch(`/api${path}`, {
        headers: { 'Content-Type': 'application/json' },
        ...options
      });
    } catch (_) {
      showConnectionBanner("<strong>⚠️ Serveur local arrêté ou injoignable :</strong> assurez-vous que la fenêtre noire <code>start-windows.bat</code> (Windows) ou le Terminal (Mac) est bien ouverte en arrière-plan, puis rechargez la page.");
      throw new Error("Serveur local arrêté (gardez la fenêtre start-windows.bat / Terminal ouverte)");
    }
    showConnectionBanner(null);
    const data = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(data.error || `HTTP ${res.status}`);
    return data;
  }

  // --- AUDIO CHIME (Web Audio API — zero external audio file needed) ---
  function playAlertSound() {
    if (state.settings.sound_enabled !== 'true') return;
    try {
      const AudioCtx = window.AudioContext || window.webkitAudioContext;
      if (!AudioCtx) return;
      const ctx = new AudioCtx();
      const notes = [587.33, 880.0, 1174.66]; // D5 -> A5 -> D6 crisp alert triad
      notes.forEach((freq, i) => {
        const osc = ctx.createOscillator();
        const gain = ctx.createGain();
        osc.type = 'triangle';
        osc.frequency.setValueAtTime(freq, ctx.currentTime + i * 0.09);
        gain.gain.setValueAtTime(0.001, ctx.currentTime + i * 0.09);
        gain.gain.exponentialRampToValueAtTime(0.14, ctx.currentTime + i * 0.09 + 0.02);
        gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + i * 0.09 + 0.28);
        osc.connect(gain);
        gain.connect(ctx.destination);
        osc.start(ctx.currentTime + i * 0.09);
        osc.stop(ctx.currentTime + i * 0.09 + 0.3);
      });
    } catch (_) {
      // Autoplay blocked before user interaction
    }
  }

  // --- BROWSER PUSH NOTIFICATIONS ---
  function updatePushButton() {
    const btn = $('btnEnablePush');
    const lbl = $('pushBtnLabel');
    if (!('Notification' in window)) {
      lbl.textContent = 'Push non supporté';
      btn.disabled = true;
      return;
    }
    if (Notification.permission === 'granted') {
      btn.classList.add('active-push');
      lbl.textContent = 'Push actif';
    } else if (Notification.permission === 'denied') {
      btn.classList.remove('active-push');
      lbl.textContent = 'Push bloqué';
    } else {
      btn.classList.remove('active-push');
      lbl.textContent = 'Activer Push';
    }
  }

  async function requestPushPermission() {
    if (!('Notification' in window)) return;
    const perm = await Notification.requestPermission();
    updatePushButton();
    if (perm === 'granted') {
      showToast('Notifications Push activées', 'Vous recevrez une alerte instantanée dès qu’un produit Pokémon FR est restocké en Suisse.', null, 'toast-info');
    }
  }

  function fireBrowserNotification(ev) {
    if (state.settings.browser_notifications !== 'true') return;
    if (!('Notification' in window) || Notification.permission !== 'granted') return;
    if (ev.event_type === 'OUT_OF_STOCK') return;

    const meta = eventMeta(ev.event_type);
    const title = `${meta.label} — ${ev.store_name}`;
    const body = `${ev.product_title}\n${formatCHF(ev.price_chf)} (${ev.category || 'TCG'} • ${ev.language || 'FR'})`;

    try {
      const notif = new Notification(title, {
        body,
        icon: ev.image_url || undefined,
        tag: `pokealert-${ev.id}`
      });
      notif.onclick = () => {
        window.focus();
        if (ev.product_url) window.open(ev.product_url, '_blank', 'noopener');
        notif.close();
      };
    } catch (_) {
      // Ignore browser restriction
    }
  }

  // --- TOASTS ---
  function showToast(title, body, url = null, extraClass = '') {
    const container = $('toastContainer');
    const el = document.createElement('div');
    el.className = `toast ${extraClass}`;
    el.innerHTML = `
      <div class="toast-title">${escapeHtml(title)}</div>
      <div class="toast-body">${escapeHtml(body)}</div>
      ${url ? `<a class="toast-link" href="${escapeHtml(url)}" target="_blank" rel="noopener">Ouvrir le produit ↗</a>` : ''}
    `;
    container.prepend(el);
    setTimeout(() => {
      el.style.opacity = '0';
      el.style.transition = 'opacity 0.3s';
      setTimeout(() => el.remove(), 320);
    }, 7000);
  }

  // --- RENDERING ---
  function renderOverview(stats, monitor) {
    if (stats) {
      $('kpiInStock').textContent = stats.fr_sealed_in_stock;
      $('kpiInStockMeta').textContent = `sur ${stats.fr_sealed_total} produits FR scellés`;

      $('kpiEvents24h').textContent = stats.events_24h;
      $('kpiEventsMeta').textContent = `${stats.restocks_24h} restocks • ${stats.new_products_24h} nouveautés`;

      $('kpiStores').textContent = `${stats.enabled_stores} / ${stats.total_stores}`;
      $('kpiStoresMeta').textContent = `${stats.indep_stores} indépendants • ${stats.major_stores} grandes enseignes`;

      $('kpiTotal').textContent = stats.total_products;
      $('kpiTotalMeta').textContent = `${stats.total_in_stock} produits FR en stock`;

      const badge = $('unreadBadge');
      if (stats.unread_events > 0) {
        badge.textContent = stats.unread_events;
        badge.classList.remove('hidden');
      } else {
        badge.classList.add('hidden');
      }

      const fCount = stats.followed_count || 0;
      const fBadge = $('followedBadge');
      if (fBadge) {
        fBadge.textContent = fCount;
        fBadge.classList.toggle('hidden', fCount <= 0);
      }
      const catFol = $('catFollowedCount');
      if (catFol) catFol.textContent = fCount;
    }

    if (monitor) {
      state.monitor = monitor;
      const dot = $('statusDot');
      const lbl = $('statusLabel');
      const sub = $('statusSub');
      const wrap = $('scanProgressWrap');
      const bar = $('scanProgressBar');
      const scanBtn = $('btnScanNow');

      if (monitor.scanning) {
        dot.className = 'status-dot scanning';
        lbl.textContent = `Scan en cours (${monitor.progress_current}/${monitor.progress_total})`;
        sub.textContent = monitor.current_store ? `Boutique : ${monitor.current_store}` : 'Analyse...';
        wrap.classList.remove('hidden');
        const pct = monitor.progress_total > 0 ? Math.round((monitor.progress_current / monitor.progress_total) * 100) : 15;
        bar.style.width = `${Math.max(8, pct)}%`;
        scanBtn.disabled = true;
      } else {
        wrap.classList.add('hidden');
        scanBtn.disabled = false;
        const autoOn = state.settings.auto_scan_enabled !== 'false';
        dot.className = autoOn ? 'status-dot' : 'status-dot paused';
        lbl.textContent = autoOn ? 'Surveillance active' : 'Surveillance en pause';
        sub.textContent = monitor.last_full_scan_at
          ? `Dernier scan : ${timeAgo(monitor.last_full_scan_at)}`
          : 'Prêt pour le premier scan';
      }
    }
  }

  function renderFeed() {
    const container = $('feedList');
    if (!state.events.length) {
      container.innerHTML = `
        <div class="empty-state">
          <div class="empty-icon">📡</div>
          <h3>Aucune alerte pour ces filtres</h3>
          <p>Dès qu'un magasin suisse remet en stock un ancien produit ou publie un nouveau produit Pokémon, l'alerte apparaîtra ici instantanément. Vous pouvez aussi cliquer sur <strong>⚡ Tester alerte</strong> en haut pour vérifier vos notifications.</p>
        </div>
      `;
      return;
    }

    container.innerHTML = state.events.map((ev) => {
      const m = eventMeta(ev.event_type);
      const storeTypePill = ev.store_type === 'grande_enseigne'
        ? '<span class="pill pill-major">Grande enseigne</span>'
        : '<span class="pill pill-indep">Indépendant</span>';
      const thumb = ev.image_url
        ? `<img class="event-thumb" src="${escapeHtml(ev.image_url)}" alt="" loading="lazy" onerror="this.outerHTML='<div class=event-thumb>${categoryIcon(ev.category)}</div>'">`
        : `<div class="event-thumb">${categoryIcon(ev.category)}</div>`;

      return `
        <article class="event-card type-${escapeHtml(ev.event_type)}">
          ${thumb}
          <div class="event-body">
            <div class="event-tags">
              <span class="pill ${m.cls}">${m.label}</span>
              ${ev.matched_keyword ? `<span class="pill pill-priority">⭐ ${escapeHtml(ev.matched_keyword)}</span>` : ''}
              <span class="pill pill-store">${escapeHtml(ev.store_name)}</span>
              ${storeTypePill}
              ${ev.category ? `<span class="pill pill-cat">${escapeHtml(ev.category)}</span>` : ''}
              ${ev.language ? `<span class="pill pill-fr">${escapeHtml(ev.language)}</span>` : ''}
              ${msrpBadgeHtml(ev)}
            </div>
            <div class="event-title" title="${escapeHtml(ev.product_title)}">${escapeHtml(ev.product_title)}</div>
            <div class="event-meta">${timeAgo(ev.created_at)}</div>
          </div>
          <div class="event-right">
            <div class="price-box">
              <div class="price-chf">${formatCHF(ev.price_chf)}</div>
              ${boosterPriceHtml(ev)}
              ${ev.old_price_chf && ev.price_chf && Number(ev.old_price_chf) > Number(ev.price_chf)
                ? `<div class="price-old">${formatCHF(ev.old_price_chf)}</div>` : ''}
            </div>
            ${ev.product_id && !String(ev.product_id).startsWith('demo::')
              ? `<button class="btn-compare" data-compare-id="${escapeHtml(ev.product_id)}" title="Comparer les prix entre magasins suisses">⚖️</button>` : ''}
            <a class="btn-buy" href="${escapeHtml(ev.product_url)}" target="_blank" rel="noopener">Voir ↗</a>
          </div>
        </article>
      `;
    }).join('');
  }

  function renderCatalog() {
    const grid = $('catalogGrid');
    const inStockCount = state.products.filter((p) => Number(p.in_stock) === 1).length;
    $('catalogMeta').textContent = `${state.products.length} item${state.products.length > 1 ? 's' : ''} affiché${state.products.length > 1 ? 's' : ''} (${inStockCount} en stock • ${state.products.length - inStockCount} indisponible${state.products.length - inStockCount > 1 ? 's' : ''} grisé${state.products.length - inStockCount > 1 ? 's' : ''})`;

    if (!state.products.length) {
      grid.innerHTML = `
        <div class="empty-state" style="grid-column: 1 / -1;">
          <div class="empty-icon">🃏</div>
          <h3>Aucun produit trouvé</h3>
          <p>Lancez un scan ou élargissez vos filtres (par exemple « Tous » ou « Toutes les séries »).</p>
        </div>
      `;
      return;
    }

    const renderCard = (p) => {
      const inStock = Number(p.in_stock) === 1;
      const isPre = Number(p.is_preorder) === 1;
      const isPlaceholder = Boolean(p.is_placeholder);

      if (isPlaceholder) {
        const refKeyword = p.watch_keyword || p.set_name || p.title;
        return `
          <article class="product-card out-of-stock is-placeholder">
            <div class="product-img-wrap">
              <span class="stock-ribbon out">INDISPONIBLE</span>
              <span class="lang-ribbon">FR</span>
              <div class="product-placeholder">${categoryIcon(p.category)}</div>
            </div>
            <div class="product-content">
              <div class="product-badges">
                <span class="pill pill-cat">${escapeHtml(p.category)}</span>
                ${p.set_name ? `<span class="pill pill-fr">${escapeHtml(p.set_name)}</span>` : ''}
              </div>
              <div class="product-title" title="${escapeHtml(p.title)}">${escapeHtml(p.title)}</div>
              <div class="product-store">⏳ Aucun stock en Suisse pour l’instant</div>
              <div class="product-footer">
                <div>
                  <div class="msrp-muted">MSRP : ${escapeHtml(p.msrp_ref || '—')}</div>
                  ${p.booster_count ? `<div class="price-per-booster">${p.booster_count} booster${p.booster_count > 1 ? 's' : ''}</div>` : ''}
                </div>
                <div class="product-footer-actions">
                  <button class="btn-follow" data-ref-alert-kw="${escapeHtml(refKeyword)}" data-ref-alert-cat="${escapeHtml(p.category || 'ALL')}" title="Être alerté dès qu’un magasin suisse met ce produit en stock">
                    🔔 M’alerter
                  </button>
                </div>
              </div>
            </div>
          </article>
        `;
      }

      const ribbon = isPre
        ? '<span class="stock-ribbon pre">PRÉCOMMANDE</span>'
        : (inStock ? '<span class="stock-ribbon in">EN STOCK</span>' : '<span class="stock-ribbon out">RUPTURE</span>');
      const imgHtml = p.image_url
        ? `<img src="${escapeHtml(p.image_url)}" alt="" loading="lazy" onerror="this.outerHTML='<div class=product-placeholder>${categoryIcon(p.category)}</div>'">`
        : `<div class="product-placeholder">${categoryIcon(p.category)}</div>`;

      const multiStores = p.is_grouped && Number(p.stores_total || 1) > 1;
      const storeSummary = multiStores
        ? `🏪 <strong>${p.stores_in_stock || 0}</strong> magasin${(p.stores_in_stock || 0) > 1 ? 's' : ''} en stock (sur ${p.stores_total}) • Meilleur : ${escapeHtml(p.store_name)}`
        : `🏪 ${escapeHtml(p.store_name)} • ${escapeHtml(p.canton || 'Suisse')}`;
      const storeChipsHtml = (multiStores && Array.isArray(p.store_offers) && p.store_offers.length)
        ? `<div class="store-chips">${p.store_offers.map((o) => {
            const pTxt = o.price_chf ? `CHF ${Number(o.price_chf).toFixed(2)}` : '';
            return `<span class="store-chip ${Number(o.in_stock) === 1 ? 'in' : ''}">${escapeHtml(o.store_name)}${pTxt ? ` · ${pTxt}` : ''}</span>`;
          }).join('')}${p.stores_total > p.store_offers.length ? `<span class="store-chip">+${p.stores_total - p.store_offers.length}</span>` : ''}</div>`
        : '';

      return `
        <article class="product-card ${inStock ? 'in-stock-card' : 'out-of-stock'}" data-compare-card="${escapeHtml(p.id)}" title="Cliquer pour comparer le prix dans tous les magasins suisses">
          <div class="product-img-wrap">
            ${ribbon}
            <span class="lang-ribbon">${multiStores ? `${p.stores_total} shops` : escapeHtml(p.language || 'FR')}</span>
            ${imgHtml}
          </div>
          <div class="product-content">
            <div class="product-badges">
              <span class="pill pill-cat">${escapeHtml(p.category)}</span>
              ${msrpBadgeHtml(p)}
              ${!multiStores ? (p.store_type === 'grande_enseigne'
                ? '<span class="pill pill-major">Grande enseigne</span>'
                : '<span class="pill pill-indep">Indépendant</span>') : '<span class="pill pill-best">⚖️ Multi-magasins</span>'}
              ${p.set_name ? `<span class="pill pill-fr">${escapeHtml(p.set_name)}</span>` : ''}
            </div>
            <div class="product-title" title="${escapeHtml(p.title)}">${escapeHtml(p.title)}</div>
            <div class="product-store">${storeSummary}</div>
            ${storeChipsHtml}
            <div class="product-footer">
              <div>
                <div class="price-chf">${multiStores ? '<span class="price-from-prefix">Dès</span>' : ''}${formatCHF(p.price_chf)}</div>
                ${boosterPriceHtml(p)}
                ${p.compare_at_price ? `<div class="price-old">${formatCHF(p.compare_at_price)}</div>` : ''}
              </div>
              <div class="product-footer-actions">
                <button class="btn-follow ${p.is_followed ? 'followed' : ''}" data-follow-id="${escapeHtml(p.id)}" data-followed="${p.is_followed ? '1' : '0'}" title="${p.is_followed ? 'Ne plus suivre ce produit' : 'Suivre ce produit (alerte prioritaire restock / prix)'}">
                  ${p.is_followed ? '⭐ Suivi' : '☆ Suivre'}
                </button>
                <button class="btn-compare" data-compare-id="${escapeHtml(p.id)}" title="Comparer dans tous les magasins">⚖️</button>
                <a class="btn-buy" href="${escapeHtml(p.url)}" target="_blank" rel="noopener">
                  ${inStock ? 'Acheter ↗' : 'Voir ↗'}
                </a>
              </div>
            </div>
          </div>
        </article>
      `;
    };

    if ($('catSort').value === 'set') {
      const groups = new Map();
      state.products.forEach((p) => {
        const key = p.set_name || 'Autres séries / Coffrets génériques';
        if (!groups.has(key)) groups.set(key, []);
        groups.get(key).push(p);
      });
      let html = '';
      groups.forEach((items, label) => {
        const isME = label.startsWith('ME');
        const isEV = label.startsWith('EV');
        const cls = isME ? 'block-me' : (isEV ? '' : 'block-other');
        const icon = isME ? '⚡' : (isEV ? '🔴' : '🎴');
        const availCnt = items.filter((it) => Number(it.in_stock) === 1).length;
        html += `
          <div class="series-group-header ${cls}">
            <span>${icon} ${escapeHtml(label)}</span>
            <span class="count-pill">${availCnt} / ${items.length} en stock</span>
          </div>
        `;
        html += items.map(renderCard).join('');
      });
      grid.innerHTML = html;
    } else {
      grid.innerHTML = state.products.map(renderCard).join('');
    }
  }

  function renderSetsDropdown() {
    const sel = $('catSet');
    if (!sel || !state.sets.length) return;
    const prev = sel.value || 'ALL';
    const meSets = state.sets.filter((s) => s.block === 'ME');
    const evSets = state.sets.filter((s) => s.block === 'EV');

    sel.innerHTML = `
      <option value="ALL">Toutes les séries</option>
      <option value="BLOCK_ME_EV">Blocs Méga-Évolutions & Écarlate et Violet</option>
      <option value="BLOCK_ME">⚡ Tout le bloc Méga-Évolutions (ME)</option>
      <option value="BLOCK_EV">🔴 Tout le bloc Écarlate et Violet (EV)</option>
      <optgroup label="Bloc Méga-Évolutions (ME)">
        ${meSets.map((s) => `<option value="${escapeHtml(s.name)}">${escapeHtml(s.name)}</option>`).join('')}
      </optgroup>
      <optgroup label="Bloc Écarlate et Violet (EV)">
        ${evSets.map((s) => `<option value="${escapeHtml(s.name)}">${escapeHtml(s.name)}</option>`).join('')}
      </optgroup>
    `;
    sel.value = prev;
  }

  function renderStores() {
    const indep = state.stores.filter((s) => s.store_type === 'independant');
    const major = state.stores.filter((s) => s.store_type === 'grande_enseigne');

    $('indepCount').textContent = indep.length;
    $('majorCount').textContent = major.length;

    // Populate store filter dropdown in Catalog tab
    const sel = $('catStore');
    const currentVal = sel.value;
    sel.innerHTML = '<option value="ALL">Boutique : Toutes</option>' +
      state.stores.map((s) => `<option value="${escapeHtml(s.id)}">${escapeHtml(s.name)}</option>`).join('');
    sel.value = currentVal || 'ALL';

    const cardHtml = (s) => {
      const enabled = Number(s.enabled) === 1;
      const healthCls = s.status === 'ok' ? 'health-ok'
        : s.status === 'blocked' ? 'health-blocked'
        : s.status === 'error' ? 'health-error' : 'health-idle';
      const adapterLabel = (s.detected_adapter || s.adapter || 'auto').toUpperCase();

      return `
        <div class="store-card ${enabled ? '' : 'disabled'}">
          <div class="store-top">
            <div>
              <div class="store-name">${escapeHtml(s.name)}</div>
              <div class="store-canton">📍 ${escapeHtml(s.canton || 'Suisse')} • <span class="pill pill-cat">${escapeHtml(adapterLabel)}</span></div>
            </div>
            <label class="switch" title="${enabled ? 'Désactiver' : 'Activer'}">
              <input type="checkbox" ${enabled ? 'checked' : ''} data-toggle-store="${escapeHtml(s.id)}" />
              <span class="slider"></span>
            </label>
          </div>
          <div class="store-health ${healthCls}">
            <span>${escapeHtml(s.status_message || 'En attente')}</span>
            <span>${s.last_scanned_at ? timeAgo(s.last_scanned_at) : ''}</span>
          </div>
          <div class="store-stats">
            <span>📦 <strong>${s.products_count || 0}</strong> produits</span>
            <span>✅ <strong>${s.in_stock_count || 0}</strong> en stock</span>
          </div>
          <div class="store-actions">
            <div style="display:flex;gap:6px;">
              <button class="btn btn-secondary btn-sm" data-scan-store="${escapeHtml(s.id)}">↻ Scanner</button>
              <a class="btn btn-ghost btn-sm" href="${escapeHtml(s.scan_url || s.url)}" target="_blank" rel="noopener">Site ↗</a>
            </div>
            <button class="btn btn-ghost btn-sm" data-delete-store="${escapeHtml(s.id)}" title="Supprimer ce magasin">🗑</button>
          </div>
        </div>
      `;
    };

    $('storesIndepGrid').innerHTML = indep.map(cardHtml).join('');
    $('storesMajorGrid').innerHTML = major.map(cardHtml).join('');
  }

  function renderWatchlist() {
    const el = $('watchlistItems');
    if (!state.watchlist.length) {
      el.innerHTML = '<p class="muted">Aucun mot-clé configuré.</p>';
      return;
    }
    el.innerHTML = state.watchlist.map((w) => `
      <div class="wl-item">
        <div>
          <div class="wl-kw">⭐ ${escapeHtml(w.keyword)}</div>
          <div class="wl-meta">
            Catégorie : ${escapeHtml(w.category || 'Toutes')}
            ${w.max_price_chf ? ` • Prix max : CHF ${Number(w.max_price_chf).toFixed(2)}` : ' • Sans limite de prix'}
          </div>
        </div>
        <button class="btn btn-ghost btn-sm" data-del-wl="${w.id}">Supprimer</button>
      </div>
    `).join('');
  }

  function renderSettingsForm(s) {
    $('setInterval').value = s.scan_interval_seconds || '120';
    $('setAutoScan').checked = s.auto_scan_enabled === 'true';
    $('setMacosNotif').checked = s.macos_notifications === 'true';
    $('setBrowserNotif').checked = s.browser_notifications === 'true';
    $('setSound').checked = s.sound_enabled === 'true';
    $('setSealedOnly').checked = s.filter_sealed_only === 'true';
    $('setAntiScalper').checked = s.filter_anti_scalper !== 'false';
    $('setNotifyRestock').checked = s.notify_restock === 'true';
    $('setNotifyNew').checked = s.notify_new_product === 'true';
    $('setNotifyPreorder').checked = s.notify_preorder === 'true';
    $('setNotifyPriceDrop').checked = s.notify_price_drop === 'true';
    $('setDiscord').value = s.discord_webhook_url || '';
    $('setTgToken').value = s.telegram_bot_token || '';
    $('setTgChat').value = s.telegram_chat_id || '';
  }

  // --- DATA LOADERS ---
  async function loadOverview() {
    const data = await api('/overview');
    state.settings = data.settings || {};
    if (data.sets && data.sets.length && !state.sets.length) {
      state.sets = data.sets;
      renderSetsDropdown();
    }
    renderOverview(data.stats, data.monitor);
    renderSettingsForm(state.settings);
  }

  async function loadEvents() {
    const params = new URLSearchParams({
      limit: '100',
      event_type: state.feedFilterType,
      store_type: $('feedStoreType').value,
      french_only: 'true',
      sealed_only: String($('feedSealedOnly').checked),
      anti_scalper: String($('feedAntiScalper').checked)
    });
    const data = await api(`/events?${params.toString()}`);
    state.events = data.events || [];
    if (state.events.length && state.events[0].id > state.lastEventId) {
      state.lastEventId = state.events[0].id;
    }
    renderFeed();
  }

  async function loadProducts() {
    const params = new URLSearchParams({
      search: $('catSearch').value.trim(),
      stock: $('catStock').value,
      category: $('catCategory').value,
      set_name: $('catSet').value,
      store_type: $('catStoreType').value,
      store_id: $('catStore').value,
      language: 'FR',
      max_price: $('catMaxPrice').value,
      sort: $('catSort').value,
      sealed_only: String($('catSealedOnly').checked),
      anti_scalper: String($('catAntiScalper').checked),
      followed_only: String($('catFollowedOnly').checked),
      grouped: String($('catGrouped').checked),
      limit: '450'
    });
    const data = await api(`/products?${params.toString()}`);
    state.products = data.products || [];
    renderCatalog();
  }

  async function loadStores() {
    const data = await api('/stores');
    state.stores = data.stores || [];
    renderStores();
  }

  async function loadWatchlist() {
    const data = await api('/watchlist');
    state.watchlist = data.watchlist || [];
    renderWatchlist();
  }

  async function loadFollowed() {
    const data = await api('/followed');
    state.followed = data.followed || [];
    renderFollowed();
  }

  function renderFollowed() {
    const el = $('followedList');
    if (!el) return;
    if (!state.followed.length) {
      el.innerHTML = '<p class="muted" style="margin-bottom:0;">Aucun produit suivi pour le moment. Cliquez sur <strong>☆ Suivre</strong> sur n’importe quelle carte du Catalogue (même en rupture) pour être alerté en priorité dès son retour en stock !</p>';
      return;
    }

    el.innerHTML = state.followed.map((f) => {
      const inStock = Number(f.in_stock) === 1;
      const stockPill = inStock
        ? '<span class="pill pill-restock">✅ EN STOCK</span>'
        : '<span class="pill pill-oos">❌ RUPTURE</span>';
      return `
        <div class="followed-row">
          <div style="flex:1;min-width:0;">
            <div style="display:flex;gap:6px;flex-wrap:wrap;align-items:center;margin-bottom:3px;">
              ${stockPill}
              <span class="pill pill-store">🏪 ${escapeHtml(f.store_name || '')}</span>
              ${f.category ? `<span class="pill pill-cat">${escapeHtml(f.category)}</span>` : ''}
              ${msrpBadgeHtml(f)}
            </div>
            <div style="font-weight:700;font-size:0.9rem;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;" title="${escapeHtml(f.title)}">${escapeHtml(f.title)}</div>
          </div>
          <div style="display:flex;align-items:center;gap:10px;flex-shrink:0;">
            <div class="price-box">
              <div class="price-chf">${formatCHF(f.price_chf)}</div>
              ${boosterPriceHtml(f)}
            </div>
            <a class="btn-buy" href="${escapeHtml(f.url)}" target="_blank" rel="noopener">${inStock ? 'Acheter ↗' : 'Voir ↗'}</a>
            <button class="btn btn-ghost btn-sm" data-unfollow-id="${escapeHtml(f.product_id)}" title="Arrêter de suivre">Retirer</button>
          </div>
        </div>
      `;
    }).join('');
  }

  async function toggleFollowProduct(productId, currentlyFollowed, btnEl = null) {
    try {
      if (currentlyFollowed) {
        await api(`/products/${encodeURIComponent(productId)}/follow`, { method: 'DELETE' });
        showToast('Suivi retiré', 'Ce produit ne fait plus partie de vos suivis prioritaires.', null, 'toast-info');
      } else {
        await api(`/products/${encodeURIComponent(productId)}/follow`, { method: 'POST', body: JSON.stringify({}) });
        showToast('⭐ Produit suivi !', 'Vous recevrez une alerte prioritaire dès qu’il revient en stock ou baisse de prix.', null, 'toast-info');
      }

      const nowFollowed = !currentlyFollowed;
      if (btnEl) {
        btnEl.dataset.followed = nowFollowed ? '1' : '0';
        btnEl.classList.toggle('followed', nowFollowed);
        btnEl.textContent = nowFollowed ? '⭐ Suivi' : '☆ Suivre';
      }

      // Sync local state cleanly
      state.products.forEach((p) => { if (p.id === productId) p.is_followed = nowFollowed; });
      if (state.compareData && state.compareData.matches) {
        state.compareData.matches.forEach((m) => { if (m.id === productId) m.is_followed = nowFollowed; });
      }
      loadOverview();
      loadFollowed();
      if ($('catFollowedOnly') && $('catFollowedOnly').checked) loadProducts();
    } catch (err) {
      showToast('Erreur suivi', err.message, null, 'toast-info');
    }
  }

  // --- FRENCH RELEASE CALENDAR ---
  const MONTHS_FR = ['JAN', 'FÉV', 'MAR', 'AVR', 'MAI', 'JUIN', 'JUIL', 'AOÛT', 'SEPT', 'OCT', 'NOV', 'DÉC'];

  async function loadCalendar() {
    const data = await api('/calendar');
    state.calendar = data.releases || [];
    renderCalendar();
  }

  function renderCalendar() {
    const upcoming = state.calendar
      .filter((r) => r.is_upcoming)
      .sort((a, b) => a.days_until - b.days_until);
    const recent = state.calendar
      .filter((r) => !r.is_upcoming)
      .sort((a, b) => b.days_until - a.days_until);

    $('calUpcomingCount').textContent = upcoming.length;
    $('calRecentCount').textContent = recent.length;

    const cardHtml = (r) => {
      const parts = String(r.release_date || '').split('-');
      const year = parts[0] || '';
      const month = MONTHS_FR[(parseInt(parts[1], 10) || 1) - 1] || '';
      const day = parts[2] || '';

      let countdownPill = '';
      if (r.days_until > 0) {
        countdownPill = `<span class="pill pill-preorder">⏳ Dans ${r.days_until} jour${r.days_until > 1 ? 's' : ''}</span>`;
      } else if (r.days_until === 0) {
        countdownPill = '<span class="pill pill-restock">🎉 Sortie aujourd’hui !</span>';
      } else {
        const ago = Math.abs(r.days_until);
        countdownPill = `<span class="pill pill-cat">Sorti il y a ${ago} j</span>`;
      }

      const kindLabel = r.kind === 'extension' ? 'Extension majeure'
        : r.kind === 'special' ? 'Extension spéciale'
        : r.kind === 'event' ? 'Avant-premières' : 'Coffret / Collection';

      const swissTxt = r.swiss_in_stock > 0
        ? `✅ <strong>${r.swiss_in_stock}</strong> en stock en Suisse${r.min_price_chf ? ` (dès CHF ${Number(r.min_price_chf).toFixed(2)})` : ''}`
        : (r.swiss_preorders > 0
            ? `📦 <strong>${r.swiss_preorders}</strong> précommande(s) détectée(s)`
            : (r.swiss_total > 0 ? `${r.swiss_total} produit(s) suivi(s) (actuellement en rupture)` : 'En attente des premières mises en ligne suisses'));

      return `
        <article class="cal-card ${r.is_upcoming ? 'upcoming' : ''}">
          <div class="cal-date-box">
            <span class="cal-day">${escapeHtml(day)}</span>
            <span class="cal-month">${escapeHtml(month)}</span>
            <span class="cal-year">${escapeHtml(year)}</span>
          </div>
          <div class="cal-body">
            <div class="cal-top-tags">
              <span class="pill pill-fr">${escapeHtml(r.code)}</span>
              <span class="pill pill-store">${escapeHtml(kindLabel)}</span>
              ${countdownPill}
            </div>
            <div class="cal-title">${escapeHtml(r.title)}</div>
            <div class="cal-highlights">✨ ${escapeHtml(r.highlights)}</div>
            <div class="cal-products">📦 ${escapeHtml(r.products_expected)}</div>
            <div class="cal-footer">
              <div class="cal-swiss-info">${swissTxt}</div>
              <div class="cal-actions">
                <button class="btn-follow ${r.is_watched ? 'followed' : ''}" data-cal-watch="${escapeHtml(r.watch_keyword)}" ${r.is_watched ? 'disabled' : ''}>
                  ${r.is_watched ? '🔔 Alerte active' : '🔔 Alerte sortie'}
                </button>
                <button class="btn btn-secondary btn-sm" data-cal-open-set="${escapeHtml(r.set_name || '')}" data-cal-open-query="${escapeHtml(r.search_query || '')}">
                  Voir en Suisse ↗
                </button>
              </div>
            </div>
          </div>
        </article>
      `;
    };

    $('calendarUpcoming').innerHTML = upcoming.length
      ? upcoming.map(cardHtml).join('')
      : '<div class="empty-state" style="grid-column:1/-1;">Aucune sortie future planifiée.</div>';
    $('calendarRecent').innerHTML = recent.map(cardHtml).join('');
  }

  // --- CROSS-STORE PRICE COMPARATOR MODAL ---
  async function openCompareModal(productId) {
    state.compareProductId = productId;
    const modal = $('compareModal');
    modal.classList.remove('hidden');
    $('compareSubtitle').textContent = 'Recherche dans tous les magasins suisses...';
    $('compareTarget').innerHTML = '';
    $('compareStats').innerHTML = '';
    $('compareList').innerHTML = '<div class="empty-state" style="padding:28px;">Chargement des prix...</div>';

    await fetchAndRenderCompare();
  }

  async function fetchAndRenderCompare() {
    if (!state.compareProductId) return;
    try {
      const data = await api(`/products/${encodeURIComponent(state.compareProductId)}/compare`);
      state.compareData = data;
      renderCompareModal();
    } catch (err) {
      $('compareList').innerHTML = `<div class="empty-state" style="padding:24px;">Erreur : ${escapeHtml(err.message)}</div>`;
    }
  }

  function renderCompareModal() {
    const data = state.compareData;
    if (!data || !data.target) return;

    const t = data.target;
    const s = data.summary || {};
    const includeOos = $('cmpIncludeOos').checked;
    const rows = (data.matches || []).filter((m) => includeOos || Number(m.in_stock) === 1);

    $('compareSubtitle').textContent = `${t.category}${t.set_name ? ` • ${t.set_name}` : ''} • ${t.language || 'FR'}${t.msrp_ref ? ` • MSRP Suisse : ${t.msrp_ref}` : ''}`;

    const thumb = t.image_url
      ? `<img class="compare-target-thumb" src="${escapeHtml(t.image_url)}" alt="" onerror="this.outerHTML='<div class=compare-target-thumb>${categoryIcon(t.category)}</div>'">`
      : `<div class="compare-target-thumb">${categoryIcon(t.category)}</div>`;

    $('compareTarget').innerHTML = `
      ${thumb}
      <div style="flex:1;min-width:0;">
        <div style="font-weight:800;font-size:0.95rem;margin-bottom:4px;">${escapeHtml(t.canonical_title || t.title)}</div>
        <div style="display:flex;gap:6px;flex-wrap:wrap;">
          <span class="pill pill-cat">${escapeHtml(t.category)}</span>
          <span class="pill pill-fr">${escapeHtml(t.language || 'FR')}</span>
          ${t.set_name ? `<span class="pill pill-store">${escapeHtml(t.set_name)}</span>` : ''}
          ${t.msrp_ref ? `<span class="pill pill-msrp">MSRP réf. : ${escapeHtml(t.msrp_ref)}</span>` : ''}
        </div>
      </div>
    `;

    $('compareStats').innerHTML = `
      <span><strong>${s.offers_count || 0}</strong> offre${(s.offers_count || 0) > 1 ? 's' : ''} dans <strong>${s.stores_count || 0}</strong> magasin${(s.stores_count || 0) > 1 ? 's' : ''}</span>
      <span>• <strong>${s.in_stock_count || 0}</strong> en stock</span>
      ${s.savings_chf && Number(s.savings_chf) > 0
        ? `<span class="pill pill-best">💰 Jusqu'à CHF ${Number(s.savings_chf).toFixed(2)} d'écart</span>` : ''}
    `;

    if (!rows.length) {
      $('compareList').innerHTML = '<div class="empty-state" style="padding:28px;">Aucune offre en stock trouvée. Cochez « Afficher ruptures » pour voir les magasins actuellement épuisés.</div>';
      return;
    }

    $('compareList').innerHTML = rows.map((m) => {
      const inStock = Number(m.in_stock) === 1;
      const isPre = Number(m.is_preorder) === 1;
      const stockPill = isPre
        ? '<span class="pill pill-preorder">📦 PRÉCO</span>'
        : (inStock ? '<span class="pill pill-restock">✅ EN STOCK</span>' : '<span class="pill pill-oos">❌ RUPTURE</span>');
      const diffHtml = m.is_best_price
        ? '<span class="pill pill-best">🏆 Meilleur prix</span>'
        : (m.diff_from_best && Number(m.diff_from_best) > 0
            ? `<span class="diff-tag">+CHF ${Number(m.diff_from_best).toFixed(2)}</span>` : '');

      return `
        <div class="compare-row ${m.is_best_price ? 'is-best' : ''} ${inStock ? '' : 'is-oos'}">
          <div class="compare-row-left">
            <div class="compare-store-line">
              <span class="compare-store-name">🏪 ${escapeHtml(m.store_name)}</span>
              <span class="pill pill-cat">${escapeHtml(m.canton || 'Suisse')}</span>
              ${stockPill}
              <span class="pill pill-fr">${escapeHtml(m.language || 'FR')}</span>
              ${msrpBadgeHtml(m)}
              ${diffHtml}
            </div>
            <div class="compare-prod-title" title="${escapeHtml(m.title)}">${escapeHtml(m.title)}</div>
          </div>
          <div class="compare-row-right">
            <div class="price-box">
              <div class="price-chf">${formatCHF(m.price_chf)}</div>
              ${boosterPriceHtml(m)}
            </div>
            <button class="btn-follow ${m.is_followed ? 'followed' : ''}" data-follow-id="${escapeHtml(m.id)}" data-followed="${m.is_followed ? '1' : '0'}">
              ${m.is_followed ? '⭐ Suivi' : '☆ Suivre'}
            </button>
            <a class="btn-buy" href="${escapeHtml(m.url)}" target="_blank" rel="noopener">${inStock ? 'Acheter ↗' : 'Voir ↗'}</a>
          </div>
        </div>
      `;
    }).join('');
  }

  // --- LIVE SSE STREAM ---
  function handleIncomingAlert(ev) {
    if (!ev || ev.id <= state.lastEventId) return;
    state.lastEventId = ev.id;

    if (ev.event_type !== 'OUT_OF_STOCK') {
      const m = eventMeta(ev.event_type);
      showToast(
        `${m.label} — ${ev.store_name}`,
        `${ev.product_title} (${formatCHF(ev.price_chf)})`,
        ev.product_url,
        ev.event_type === 'NEW_PRODUCT' ? 'toast-new' : ''
      );
      playAlertSound();
      fireBrowserNotification(ev);
    }

    loadEvents();
    loadOverview();
    if (state.activeTab === 'catalog') loadProducts();
  }

  function connectSSE() {
    if (state.sse) state.sse.close();
    const es = new EventSource('/api/stream');
    state.sse = es;

    es.addEventListener('connected', (e) => {
      try {
        const d = JSON.parse(e.data);
        renderOverview(d.stats, d.status);
      } catch (_) {}
    });

    es.addEventListener('scan_status', (e) => {
      try {
        renderOverview(null, JSON.parse(e.data));
      } catch (_) {}
    });

    es.addEventListener('scan_done', () => {
      loadOverview();
      loadStores();
      loadEvents();
      if (state.activeTab === 'catalog') loadProducts();
    });

    es.addEventListener('alert', (e) => {
      try {
        handleIncomingAlert(JSON.parse(e.data));
      } catch (_) {}
    });

    es.onerror = () => {
      // Browser auto-reconnects; fallback poll also keeps data fresh
    };
  }

  // --- EVENTS & INTERACTIONS ---
  function bindEvents() {
    // Tabs
    document.querySelectorAll('.tab').forEach((btn) => {
      btn.addEventListener('click', () => {
        const target = btn.dataset.tab;
        state.activeTab = target;
        document.querySelectorAll('.tab').forEach((t) => t.classList.toggle('active', t === btn));
        document.querySelectorAll('.tab-panel').forEach((p) => p.classList.toggle('active', p.id === `panel-${target}`));
        if (target === 'catalog') loadProducts();
        if (target === 'calendar') loadCalendar();
        if (target === 'stores') loadStores();
        if (target === 'settings') { loadWatchlist(); loadFollowed(); }
      });
    });

    // Topbar actions
    $('btnEnablePush').addEventListener('click', requestPushPermission);

    $('btnScanNow').addEventListener('click', async () => {
      try {
        await api('/scan', { method: 'POST' });
        showToast('Scan global lancé', 'Vérification des magasins suisses en cours...', null, 'toast-info');
      } catch (err) {
        showToast('Erreur', err.message, null, 'toast-info');
      }
    });

    function showChannelFeedback(channels) {
      if (!channels) return;
      const parts = [];
      if (channels.discord && channels.discord.configured) {
        parts.push(channels.discord.ok
          ? `✅ Discord envoyé (HTTP ${channels.discord.code || 204})`
          : `❌ Discord : ${channels.discord.error || 'échec envoi'}`);
      }
      if (channels.telegram && channels.telegram.configured) {
        parts.push(channels.telegram.ok
          ? `✅ Telegram envoyé`
          : `❌ Telegram : ${channels.telegram.error || 'échec envoi'}`);
      }
      if (parts.length) {
        showToast('Statut envoi mobile', parts.join(' • '), null, 'toast-info');
      }
    }

    $('btnTestAlert').addEventListener('click', async () => {
      try {
        const res = await api('/test-notification', { method: 'POST' });
        showChannelFeedback(res.channels);
      } catch (err) {
        showToast('Erreur test', err.message);
      }
    });

    // Feed filters
    $('feedTypeChips').addEventListener('click', (e) => {
      const chip = e.target.closest('.chip');
      if (!chip) return;
      state.feedFilterType = chip.dataset.val;
      $('feedTypeChips').querySelectorAll('.chip').forEach((c) => c.classList.toggle('active', c === chip));
      loadEvents();
    });

    ['feedStoreType', 'feedSealedOnly', 'feedAntiScalper'].forEach((id) => {
      $(id).addEventListener('change', loadEvents);
    });

    $('btnMarkRead').addEventListener('click', async () => {
      await api('/events/read', { method: 'POST' });
      loadOverview();
    });

    // Catalog filters
    let searchTimer = null;
    $('catSearch').addEventListener('input', () => {
      clearTimeout(searchTimer);
      searchTimer = setTimeout(loadProducts, 220);
    });
    ['catStock', 'catCategory', 'catSet', 'catStoreType', 'catStore', 'catMaxPrice', 'catSort', 'catSealedOnly', 'catAntiScalper', 'catGrouped', 'catFollowedOnly'].forEach((id) => {
      $(id).addEventListener('change', loadProducts);
    });

    // Compare modal delegation (click any catalog card or ⚖️ compare button)
    const cmpModal = $('compareModal');
    const closeCompare = () => cmpModal.classList.add('hidden');
    $('btnCloseCompare').addEventListener('click', closeCompare);
    cmpModal.addEventListener('click', (e) => { if (e.target === cmpModal) closeCompare(); });
    $('cmpIncludeOos').addEventListener('change', renderCompareModal);

    $('compareList').addEventListener('click', (e) => {
      const fBtn = e.target.closest('[data-follow-id]');
      if (fBtn) {
        e.preventDefault();
        toggleFollowProduct(fBtn.dataset.followId, fBtn.dataset.followed === '1', fBtn);
      }
    });

    $('catalogGrid').addEventListener('click', async (e) => {
      if (e.target.closest('a.btn-buy')) return; // Let direct buy link open normally
      const refAlertBtn = e.target.closest('[data-ref-alert-kw]');
      if (refAlertBtn) {
        e.preventDefault();
        e.stopPropagation();
        const kw = refAlertBtn.dataset.refAlertKw;
        const cat = refAlertBtn.dataset.refAlertCat || 'ALL';
        await api('/watchlist', { method: 'POST', body: JSON.stringify({ keyword: kw, category: cat }) });
        refAlertBtn.classList.add('followed');
        refAlertBtn.textContent = '🔔 Alerte active';
        refAlertBtn.disabled = true;
        showToast('🔔 Alerte restock activée !', `Vous serez prévenu dès qu’un magasin suisse met « ${kw} » (${cat}) en stock.`, null, 'toast-info');
        loadWatchlist();
        return;
      }
      const fBtn = e.target.closest('[data-follow-id]');
      if (fBtn) {
        e.preventDefault();
        e.stopPropagation();
        toggleFollowProduct(fBtn.dataset.followId, fBtn.dataset.followed === '1', fBtn);
        return;
      }
      const btn = e.target.closest('[data-compare-id]');
      if (btn) {
        e.preventDefault();
        openCompareModal(btn.dataset.compareId);
        return;
      }
      const card = e.target.closest('[data-compare-card]');
      if (card) {
        openCompareModal(card.dataset.compareCard);
      }
    });

    // Followed products list (Tab 4)
    $('followedList').addEventListener('click', (e) => {
      const btn = e.target.closest('[data-unfollow-id]');
      if (!btn) return;
      toggleFollowProduct(btn.dataset.unfollowId, true);
    });

    // Calendar FR actions
    ['calendarUpcoming', 'calendarRecent'].forEach((cid) => {
      $(cid).addEventListener('click', async (e) => {
        const wBtn = e.target.closest('[data-cal-watch]');
        if (wBtn && !wBtn.disabled) {
          const kw = wBtn.dataset.calWatch;
          await api('/watchlist', { method: 'POST', body: JSON.stringify({ keyword: kw, category: 'ALL' }) });
          showToast('🔔 Alerte sortie activée', `Mot-clé « ${kw} » ajouté à votre surveillance prioritaire !`, null, 'toast-info');
          loadWatchlist();
          loadCalendar();
          return;
        }
        const oBtn = e.target.closest('[data-cal-open-set]');
        if (oBtn) {
          const setName = oBtn.dataset.calOpenSet;
          const q = oBtn.dataset.calOpenQuery;
          // Switch to Catalog tab filtered on this release
          document.querySelector('.tab[data-tab="catalog"]').click();
          $('catStock').value = 'ALL';
          $('catSet').value = setName && !q ? setName : 'ALL';
          $('catSearch').value = q || '';
          loadProducts();
        }
      });
    });

    $('feedList').addEventListener('click', (e) => {
      const btn = e.target.closest('[data-compare-id]');
      if (btn) {
        e.preventDefault();
        openCompareModal(btn.dataset.compareId);
      }
    });

    // Store cards delegation
    ['storesIndepGrid', 'storesMajorGrid'].forEach((gridId) => {
      $(gridId).addEventListener('change', async (e) => {
        const storeId = e.target.dataset.toggleStore;
        if (!storeId) return;
        await api(`/stores/${encodeURIComponent(storeId)}/toggle`, {
          method: 'POST',
          body: JSON.stringify({ enabled: e.target.checked })
        });
        loadStores();
        loadOverview();
      });

      $(gridId).addEventListener('click', async (e) => {
        const scanId = e.target.dataset.scanStore;
        if (scanId) {
          e.target.disabled = true;
          e.target.textContent = 'Scan...';
          await api(`/stores/${encodeURIComponent(scanId)}/scan`, { method: 'POST' });
          showToast('Scan boutique lancé', `Analyse en cours...`, null, 'toast-info');
          setTimeout(() => { loadStores(); loadOverview(); }, 3500);
          return;
        }
        const delId = e.target.dataset.deleteStore;
        if (delId) {
          if (!confirm('Supprimer ce magasin de la surveillance ?')) return;
          await api(`/stores/${encodeURIComponent(delId)}`, { method: 'DELETE' });
          loadStores();
          loadOverview();
        }
      });
    });

    // Add store modal
    const modal = $('addStoreModal');
    const closeModal = () => modal.classList.add('hidden');
    $('btnOpenAddStore').addEventListener('click', () => modal.classList.remove('hidden'));
    $('btnCloseModal').addEventListener('click', closeModal);
    $('btnCancelModal').addEventListener('click', closeModal);
    modal.addEventListener('click', (e) => { if (e.target === modal) closeModal(); });

    $('addStoreForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      try {
        await api('/stores', {
          method: 'POST',
          body: JSON.stringify({
            name: $('newStoreName').value.trim(),
            url: $('newStoreUrl').value.trim(),
            scan_url: $('newStoreScanUrl').value.trim(),
            store_type: $('newStoreType').value,
            canton: $('newStoreCanton').value.trim(),
            adapter: $('newStoreAdapter').value,
            default_french: $('newStoreFrench').checked
          })
        });
        $('addStoreForm').reset();
        $('newStoreCanton').value = 'Suisse';
        $('newStoreFrench').checked = true;
        closeModal();
        showToast('Magasin ajouté', 'Premier scan lancé automatiquement.', null, 'toast-info');
        loadStores();
        loadOverview();
      } catch (err) {
        alert(err.message);
      }
    });

    // Watchlist
    $('watchlistForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      await api('/watchlist', {
        method: 'POST',
        body: JSON.stringify({
          keyword: $('wlKeyword').value.trim(),
          category: $('wlCategory').value,
          max_price_chf: $('wlMaxPrice').value || null
        })
      });
      $('wlKeyword').value = '';
      $('wlMaxPrice').value = '';
      loadWatchlist();
    });

    $('watchlistItems').addEventListener('click', async (e) => {
      const id = e.target.dataset.delWl;
      if (!id) return;
      await api(`/watchlist/${id}`, { method: 'DELETE' });
      loadWatchlist();
    });

    // Settings
    async function saveSettingsForm() {
      const payload = {
        scan_interval_seconds: $('setInterval').value,
        auto_scan_enabled: String($('setAutoScan').checked),
        macos_notifications: String($('setMacosNotif').checked),
        browser_notifications: String($('setBrowserNotif').checked),
        sound_enabled: String($('setSound').checked),
        filter_french_only: 'true',
        filter_sealed_only: String($('setSealedOnly').checked),
        filter_anti_scalper: String($('setAntiScalper').checked),
        notify_restock: String($('setNotifyRestock').checked),
        notify_new_product: String($('setNotifyNew').checked),
        notify_preorder: String($('setNotifyPreorder').checked),
        notify_price_drop: String($('setNotifyPriceDrop').checked),
        discord_webhook_url: $('setDiscord').value.trim(),
        telegram_bot_token: $('setTgToken').value.trim(),
        telegram_chat_id: $('setTgChat').value.trim()
      };
      const res = await api('/settings', { method: 'PUT', body: JSON.stringify(payload) });
      state.settings = res.settings;
      loadOverview();
      return res.settings;
    }

    $('settingsForm').addEventListener('submit', async (e) => {
      e.preventDefault();
      await saveSettingsForm();
      const fb = $('saveFeedback');
      fb.textContent = '✓ Paramètres enregistrés';
      setTimeout(() => { fb.textContent = ''; }, 3000);
    });

    $('btnTestChannels').addEventListener('click', async () => {
      const btn = $('btnTestChannels');
      const fb = $('saveFeedback');
      btn.disabled = true;
      fb.textContent = 'Envoi du test...';
      try {
        await saveSettingsForm();
        const res = await api('/test-notification', { method: 'POST' });
        const ch = res.channels || {};
        const msgs = [];
        if (ch.discord && ch.discord.configured) {
          msgs.push(ch.discord.ok ? '✅ Discord OK !' : `❌ Discord : ${ch.discord.error}`);
        }
        if (ch.telegram && ch.telegram.configured) {
          msgs.push(ch.telegram.ok ? '✅ Telegram OK !' : `❌ Telegram : ${ch.telegram.error}`);
        }
        if (!msgs.length) {
          msgs.push('⚠️ Aucun webhook Discord ni bot Telegram renseigné');
        }
        fb.textContent = msgs.join(' • ');
        showChannelFeedback(ch);
      } catch (err) {
        fb.textContent = `❌ Erreur : ${err.message}`;
      } finally {
        btn.disabled = false;
      }
    });
  }

  // --- BOOT ---
  async function init() {
    updatePushButton();
    bindEvents();
    try {
      await Promise.all([loadOverview(), loadEvents(), loadStores(), loadWatchlist(), loadFollowed()]);
      connectSSE();
    } catch (_) {
      // Banner already displayed by api() explaining file:// or stopped server
    }

    // Gentle periodic UI refresh for relative timestamps & SSE safety net
    setInterval(() => {
      loadOverview().catch(() => {});
      if (state.activeTab === 'feed') loadEvents().catch(() => {});
    }, 20000);
  }

  init();
})();
