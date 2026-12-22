(() => {
  'use strict';
  const title = document.querySelector('[data-weekly-title]');
  if (!title) return;
  const records = [
    { title: 'Дариус', image: 'images/Darius_3_Fase.webp', href: 'Darius_Tom_I.html' },
    { title: 'Дан', image: 'images/dan_2.png', href: 'Dan.html' },
    { title: 'Филк', image: 'images/Filk_King.png', href: 'Filk.html' }
  ];
  const week = Math.floor(Date.now() / (7 * 24 * 60 * 60 * 1000));
  const record = records[week % records.length];
  title.textContent = record.title;
  const image = document.querySelector('[data-weekly-image]');
  image.src = record.image;
  image.alt = `${record.title} — открытое досье`;
  document.querySelector('[data-weekly-link]').href = record.href;
})();
