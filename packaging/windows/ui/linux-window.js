import {call} from './bridge.js';

export const windowAction = action => call('windowAction', action);

// Keep these controls inside the desk header so the paper layout and print
// snapshot are identical on both desktop hosts.
export function mountLinuxWindow(header, fullscreenItem) {
  const controls = document.createElement('div');
  controls.className = 's-window';
  controls.setAttribute('role', 'group');
  controls.setAttribute('aria-label', 'Window');
  const icons = {
    minimize: '<path d="M4 13h12"/>',
    maximize: '<rect x="4.5" y="4.5" width="11" height="11" rx="1"/>',
    restore: '<path d="M7.5 6V3.5h9v9H14"/><rect x="4" y="7" width="9" height="9" rx="1"/>',
    close: '<path d="m5 5 10 10m0-10L5 15"/>'
  };
  function label(button, name, icon) {
    button.title = name;
    button.setAttribute('aria-label', name);
    button.innerHTML = '<svg viewBox="0 0 20 20" aria-hidden="true">' + icons[icon] + '</svg>';
  }
  function control(action, name) {
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 's-btn';
    label(button, name, action);
    button.addEventListener('mousedown', event => event.preventDefault());
    button.onclick = () => windowAction(action);
    controls.append(button);
    return button;
  }
  control('minimize', 'Minimize');
  const maximize = control('maximize', 'Maximize');
  control('close', 'Close window');
  header.append(controls);

  function update({maximized, fullscreen}) {
    controls.hidden = fullscreen;
    label(maximize, maximized ? 'Restore window' : 'Maximize', maximized ? 'restore' : 'maximize');
    fullscreenItem.firstElementChild.textContent = fullscreen ? 'Exit full screen' : 'Full screen';
  }
  window.addEventListener('inkrail-window-state', event => update(event.detail));
  windowAction('state').then(update);

  const desk = document.getElementById('desk');
  const interactive = 'button,a,input,textarea,select,[contenteditable],.ink-desk__paper';
  let press = null;
  desk.addEventListener('mousedown', event => {
    press = null;
    if (event.button !== 0 || event.target.closest(interactive)) return;
    event.preventDefault(); // Dragging the desk should preserve the writing caret.
    if (event.detail === 2) windowAction('maximize');
    else press = {x: event.clientX, y: event.clientY};
  });
  window.addEventListener('mousemove', event => {
    if (!press || !(event.buttons & 1)) { press = null; return; }
    if (Math.hypot(event.clientX - press.x, event.clientY - press.y) < 4) return;
    press = null;
    windowAction('drag');
  });
  window.addEventListener('mouseup', () => { press = null; });
  window.addEventListener('blur', () => { press = null; });
}
