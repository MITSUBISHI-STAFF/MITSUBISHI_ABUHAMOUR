(() => {
  if (!window.isSecureContext || !/^https?:$/.test(location.protocol)) return;
  const standalone = matchMedia('(display-mode: standalone)');
  const buttons = document.querySelectorAll('[data-install]');
  const dialog = document.getElementById('fleetInstall');
  const ios = /iPhone|iPad|iPod/.test(navigator.userAgent) ||
    (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  let promptEvent;
  let installed = false;

  function updateButtons() {
    const hidden = installed || standalone.matches || navigator.standalone === true;
    buttons.forEach(button => { button.hidden = hidden; });
  }

  function showSteps() {
    let steps = 'In Chrome or Edge, use the install icon in the address bar or the browser menu. On a Mac with Safari, choose File → Add to Dock.';
    if (ios) {
      steps = 'Open this page in Safari. Tap Share, then Add to Home Screen. Turn on Open as Web App if shown, then tap Add.';
    } else if (/Android/.test(navigator.userAgent)) {
      steps = 'Open this page in Chrome. Tap the ⋮ menu, then Install app or Add to Home screen. Confirm the installation.';
    }
    dialog.querySelector('p').textContent = steps;
    dialog.showModal();
  }

  async function install() {
    if (!promptEvent) return showSteps();
    const pending = promptEvent;
    promptEvent = null;
    try {
      await pending.prompt();
      if ((await pending.userChoice).outcome === 'accepted') {
        installed = true;
        updateButtons();
      }
    } catch {
      showSteps();
    }
  }

  window.addEventListener('beforeinstallprompt', event => {
    event.preventDefault();
    promptEvent = event;
  });
  window.addEventListener('appinstalled', () => {
    installed = true;
    promptEvent = null;
    updateButtons();
  });
  standalone.addEventListener('change', updateButtons);
  dialog.querySelector('button').addEventListener('click', () => dialog.close());
  buttons.forEach(button => button.addEventListener('click', install));
  updateButtons();

  if ('serviceWorker' in navigator) {
    navigator.serviceWorker.register('./sw.js').catch(error => {
      console.warn('Fleet Master offline notice unavailable', error);
    });
  }
})();
