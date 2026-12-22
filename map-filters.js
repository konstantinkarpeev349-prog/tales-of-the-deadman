(() => {
  'use strict';
  const markers = [...document.querySelectorAll('[data-map-target]')];
  const filters = [...document.querySelectorAll('[data-map-filter]')];
  const category = marker => marker.dataset.mapTarget === 'capital' ? 'capital' : 'fortress';
  markers.forEach(marker => marker.addEventListener('click', () => {
    document.querySelector('[data-map-detail-category]').textContent = category(marker) === 'capital' ? 'Столица' : 'Крепость';
  }));
  filters.forEach(button => button.addEventListener('click', () => {
    filters.forEach(filter => filter.setAttribute('aria-pressed', String(filter === button)));
    markers.forEach(marker => {
      const visible = button.dataset.mapFilter === 'all' || button.dataset.mapFilter === category(marker);
      marker.hidden = !visible;
      const record = document.getElementById(marker.dataset.mapTarget);
      record.hidden = !visible;
    });
    const first = markers.find(marker => !marker.hidden);
    first?.click();
  }));
})();
