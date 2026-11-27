window.GBAIRAI_CONFIG = {
  supabaseUrl: "https://wqslutxpyjzaxnmlkaev.supabase.co",
  supabaseAnonKey: "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Indxc2x1dHhweWp6YXhubWxrYWV2Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTU3NTgxMTAsImV4cCI6MjExMTMzNDExMH0.nUN40YS3qhD24AKsEYiktq_tN02od8R3z-_65DJpyVE"
};

// Appli administrateur : l'adresse /admin s'installe comme une appli à part
(function () {
  if (!/^\/admin\/?$/.test(location.pathname)) return;
  var m = document.querySelector('link[rel="manifest"]');
  if (m) m.href = '/manifest-admin.webmanifest';
  document.title = 'Gbairai Admin';
  var t = document.querySelector('meta[name="apple-mobile-web-app-title"]');
  if (t) t.content = 'Gbairai Admin';
  if (location.hash !== '#admin') history.replaceState(null, '', location.pathname + '#admin');
})();
