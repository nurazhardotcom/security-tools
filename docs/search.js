/* search.js — client-side search over /search-index.json. No dependencies,
   no request until the panel opens, and plain links so it works without htmx. */
(function () {
  var state = { index: null, promise: null };
  var dlg, input, results;

  function load() {
    if (state.index) return Promise.resolve(state.index);
    if (state.promise) return state.promise;
    state.promise = fetch('/search-index.json')
      .then(function (r) { return r.json(); })
      .then(function (data) { state.index = data; return data; });
    return state.promise;
  }

  function build() {
    dlg = document.createElement('dialog');
    dlg.className = 'search-dialog';
    dlg.setAttribute('aria-label', 'Search posts');
    dlg.innerHTML =
      '<form method="dialog" class="search-form">' +
        '<input class="search-input" type="search" autocomplete="off" placeholder="Search posts" aria-label="Search posts">' +
        '<button class="search-close" value="close" aria-label="Close search">\u00d7</button>' +
      '</form><div class="search-results" role="list"></div>';
    document.body.appendChild(dlg);
    input = dlg.querySelector('.search-input');
    results = dlg.querySelector('.search-results');
    input.addEventListener('input', render);
    dlg.addEventListener('click', function (e) { if (e.target === dlg) dlg.close(); });
  }

  function score(item, q) {
    var t = (item.t || '').toLowerCase();
    var g = (item.g || '').toLowerCase();
    var d = (item.d || '').toLowerCase();
    if (t.indexOf(q) === 0) return 4;
    if (t.indexOf(q) >= 0) return 3;
    if (g.indexOf(q) >= 0) return 2;
    if (d.indexOf(q) >= 0) return 1;
    return 0;
  }

  function render() {
    var q = input.value.trim().toLowerCase();
    results.textContent = '';
    if (!q) {
      var hint = document.createElement('p');
      hint.className = 'search-hint';
      hint.textContent = 'Search ' + state.index.length + ' posts by title, tag or summary.';
      results.appendChild(hint);
      return;
    }
    var hits = state.index
      .map(function (item) { return [score(item, q), item]; })
      .filter(function (pair) { return pair[0] > 0; })
      .sort(function (a, b) { return b[0] - a[0]; })
      .slice(0, 20);
    if (!hits.length) {
      var none = document.createElement('p');
      none.className = 'search-hint';
      none.textContent = 'No post matches \u201c' + q + '\u201d.';
      results.appendChild(none);
      return;
    }
    hits.forEach(function (hit) {
      var a = document.createElement('a');
      a.className = 'search-hit';
      a.href = '/' + hit[1].s;
      var t = document.createElement('span');
      t.className = 'search-hit-title';
      t.textContent = hit[1].t;
      var d = document.createElement('span');
      d.className = 'search-hit-desc';
      d.textContent = hit[1].d || '';
      a.appendChild(t);
      a.appendChild(d);
      results.appendChild(a);
    });
  }

  function open() {
    if (!dlg) build();
    if (!dlg.open) dlg.showModal();
    load().then(render);
  }

  function mount() {
    var nav = document.querySelector('nav .nav-links') || document.querySelector('nav');
    var btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'search-trigger';
    btn.setAttribute('aria-label', 'Search posts');
    btn.innerHTML = 'Search <kbd>/</kbd>';
    btn.addEventListener('click', open);
    if (nav) nav.appendChild(btn);
    document.addEventListener('keydown', function (e) {
      if (e.key === '/' && !/^(INPUT|TEXTAREA|SELECT)$/.test(e.target.tagName)) {
        e.preventDefault();
        open();
      }
    });
    if (window.location.hash === '#search') open();
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', mount);
  } else {
    mount();
  }
})();
