(() => {
  'use strict';
  const filters = [...document.querySelectorAll('[data-collection]')];
  filters.forEach(button => button.addEventListener('click', () => {
    filters.forEach(filter => filter.setAttribute('aria-pressed', String(filter === button)));
    document.querySelectorAll('[data-product-category]').forEach(card => {
      card.hidden = button.dataset.collection !== 'all' && card.dataset.productCategory !== button.dataset.collection;
    });
  }));
  const dialog = document.querySelector('[data-request-preview]');
  document.querySelectorAll('[data-preview-product]').forEach(button => button.addEventListener('click', () => {
    dialog.querySelector('[data-preview-name]').textContent = button.dataset.previewProduct;
    dialog.showModal();
  }));
})();
