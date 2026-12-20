// اللغة: ?lang=en أو اختيار محفوظ، والعربي هو الأساسي.
(function () {
  var q = new URLSearchParams(location.search).get('lang');
  var saved = null;
  try { saved = localStorage.getItem('mm-lang'); } catch (e) {}
  var en = (q || saved) === 'en';
  function apply() {
    var h = document.documentElement;
    h.classList.toggle('en', en);
    h.lang = en ? 'en' : 'ar';
    h.dir = en ? 'ltr' : 'rtl';
    var t = document.querySelector('title');
    if (t && t.dataset[en ? 'en' : 'ar']) t.textContent = t.dataset[en ? 'en' : 'ar'];
    document.querySelectorAll('a[data-keep-lang]').forEach(function (a) {
      var u = new URL(a.getAttribute('href'), location.href);
      if (en) u.searchParams.set('lang', 'en'); else u.searchParams.delete('lang');
      a.href = u.pathname + u.search + u.hash;
    });
  }
  window.toggleLang = function () {
    en = !en;
    try { localStorage.setItem('mm-lang', en ? 'en' : 'ar'); } catch (e) {}
    apply();
  };
  apply();
  document.addEventListener('DOMContentLoaded', apply);
})();
