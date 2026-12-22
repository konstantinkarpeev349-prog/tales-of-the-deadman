(() => {
  'use strict';
  const start = document.querySelector('[data-core-start]');
  const slider = document.querySelector('[data-core-stability]');
  const resonance = document.querySelector('[data-core-resonance]');
  const status = document.querySelector('[data-core-status]');
  const result = document.querySelector('[data-core-result]');
  let timer = null;
  slider.addEventListener('input', () => { resonance.value = 100 - Number(slider.value); });
  start.addEventListener('click', () => {
    if (timer) return;
    const deadline = performance.now() + 30000;
    start.disabled = true;
    slider.disabled = false;
    timer = setInterval(() => {
      const seconds = Math.max(0, Math.ceil((deadline - performance.now()) / 1000));
      status.textContent = `Наблюдение · осталось ${seconds} с`;
      if (!seconds) {
        clearInterval(timer);
        timer = null;
        slider.disabled = true;
        result.hidden = false;
        status.textContent = 'Наблюдение завершено.';
      }
    }, 250);
  });
  addEventListener('pagehide', () => clearInterval(timer));
})();
