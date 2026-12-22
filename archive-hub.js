(() => {
  'use strict';
  const root = document.querySelector('[data-archive-levels]');
  const status = document.querySelector('[data-archive-status]');
  const roman = ['', 'I', 'II', 'III'];
  async function draw() {
    try {
      const account = await TODMArchive.account();
      const active = Boolean(account.session && !account.access?.is_banned);
      const rank = Math.min(3, TODMArchive.rank(account.access));
      let dashboard = null;
      if (active) {
        const result = await TODMAuth.client.rpc('archive_get_my_dashboard', { p_ledger_limit: 0 });
        if (!result.error) dashboard = result.data;
      }
      status.textContent = active ? `Доступ подтверждён: ${account.access?.is_author ? 'TODM V' : account.access?.is_todm_team ? 'TODM IV' : roman[rank] || '0'}.` : 'Войдите, чтобы проверить доступ к хранилищам.';
      const rules = dashboard?.rules || {};
      const thresholds = [0, Number(rules.archive_i_points) || 120, Number(rules.archive_ii_points) || 300, Number(rules.archive_iii_points) || 500];
      const points = Math.max(0, Number(dashboard?.progress?.points) || 0);
      root.innerHTML = [1, 2, 3].map(required => {
        const open = active && TODMArchive.can(account.access, required);
        const condition = required === 1 ? 'И Испытание I — не менее 7 из 10.' : required === 2 ? 'Испытание I должно быть пройдено.' : 'Высший читательский допуск.';
        const progress = active && dashboard && !account.access?.is_todm_team && !account.access?.is_author
          ? `<p>${points} / ${thresholds[required]} ОА</p><progress max="${thresholds[required]}" value="${Math.min(points, thresholds[required])}" aria-label="Очки к допуску ${roman[required]}"></progress>` : '';
        return `<article class="archive-level ${open ? '' : 'locked'}"><span class="archive-level-number">${roman[required]}</span><p class="eyebrow">Уровень допуска</p><h2>Архив ${roman[required]}</h2><p>${thresholds[required]} ОА. ${condition}</p><p>${required === 1 ? 'Рассекреченные досье и исследовательские материалы.' : 'Хранилище подготовлено для будущих архивных материалов.'}</p>${progress}<footer>${open && required === 1 ? '<a href="Archive_Level_I.html">Войти в хранилище →</a>' : open ? '<span>Материалы готовятся</span>' : `<span>Требуется допуск ${roman[required]}</span>`}</footer></article>`;
      }).join('');
      root.hidden = false;
    } catch (error) {
      status.textContent = 'Не удалось проверить уровень допуска. Попробуйте обновить страницу.';
    }
  }
  draw();
})();
