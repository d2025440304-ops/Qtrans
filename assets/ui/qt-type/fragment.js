// qt-type: one cycle (about 3.5 s). The finished picture is the markup as written: the source, the
// translation and the caret. A cycle types the source again from its first character (55 ms a
// character), holds the 250 ms debounce, shows the loading line, then lands the translation and
// holds. Every word is the page's own: the source is [data-qt-typed] as written, the translation
// [data-qt-out]. A phone and a page's still fragments are held by ui.plan, as for every fragment.
import { loop } from '../ui.js';

export default function init(root) {
  const typed = root.querySelector('[data-qt-typed]');
  const out = root.querySelector('[data-qt-out]');
  const load = root.querySelector('[data-qt-load]');
  const ph = root.querySelector('[data-qt-ph]');
  if (!typed || !out || !load || !ph) return null;
  const text = typed.textContent;
  const show = () => { typed.textContent = text; ph.hidden = true; load.hidden = true; out.hidden = false; };
  show();
  return loop(root, async api => {
    typed.textContent = text.slice(0, 1);
    ph.hidden = false; load.hidden = true; out.hidden = true;
    for (let i = 2; i <= text.length; i++) { typed.textContent = text.slice(0, i); await api.wait(55); }
    await api.wait(250);                       // the debounce: no request while the keys are still coming
    ph.hidden = true; load.hidden = false;
    await api.wait(350);
    load.hidden = true; out.hidden = false;
    await api.wait(900);
  }, { still: show, rest: 700 });
}
