'use strict';
const still = matchMedia('(prefers-reduced-motion: reduce)');

// The message that is stuck. Pull it off with the plunger, or with the button.
{
  const demo = document.querySelector('.demo'), $ = s => demo.querySelector(s);
  const plunk = $('.plunk'), lifted = $('.lifted'), hotspot = $('.quit'), finish = $('.finish'), pull = $('.pull'), again = $('.again'), caption = $('.caption');
  const words = {
    stuck: "That's all macOS tells you. Grab the plunger and pull it off.",
    found: 'Preview is the one, with Notes.pdf open. Now press the button in the window.',
    asked: 'Preview gets asked, so you could still save your work.',
    done: 'This drive is only an example. The window is a picture of the real app.',
  };
  let from = null, timer;

  const show = step => {
    demo.dataset.step = step;
    caption.textContent = words[step];
    for (const shot of demo.querySelectorAll('.shot')) {
      const isShown = shot.dataset.shot === (step === 'stuck' ? 'found' : step);
      shot.classList.toggle('is-shown', isShown);
      shot.toggleAttribute('aria-hidden', !isShown || step === 'stuck');
      if (shot.hasAttribute('aria-hidden')) shot.setAttribute('aria-hidden', 'true');
    }
    lifted.setAttribute('aria-hidden', String(step !== 'stuck'));
    // Keep the keyboard where the action is, but only if it was here already.
    const hadFocus = demo.contains(document.activeElement);
    hotspot.hidden = step !== 'found';
    pull.hidden = step !== 'stuck';
    again.hidden = finish.hidden = step !== 'done';
    if (hadFocus) ({ stuck: pull, found: hotspot, done: again })[step]?.focus({ preventScroll: true });
  };
  const stretch = k => demo.style.setProperty('--k', k);

  const popOff = async () => {
    if (demo.dataset.step !== 'stuck') return;
    from = null;
    clearTimeout(timer);
    demo.classList.remove('is-hinting', 'is-held');
    show('found');
    const flight = still.matches
      ? lifted.animate({ opacity: [1, 0] }, { duration: 200 })
      : lifted.animate([
          { transform: 'none', opacity: 1 },
          { transform: 'translate(30px, -110px) rotate(7deg)', opacity: 1, offset: .45 },
          { transform: 'translate(90px, -260px) rotate(16deg)', opacity: 0 },
        ], { duration: 520, easing: 'cubic-bezier(.3, 0, .6, 1)' });
    await flight.finished;
    demo.classList.add('is-off');
    stretch(0);
  };

  plunk.addEventListener('pointerdown', e => {
    if (demo.dataset.step !== 'stuck' || e.button) return;
    e.preventDefault();
    clearTimeout(timer);
    demo.classList.remove('is-hinting');
    demo.classList.add('is-held');
    from = [e.clientX, e.clientY];
    plunk.setPointerCapture(e.pointerId);
  });
  plunk.addEventListener('pointermove', e => {
    if (!from) return;
    const k = Math.min(1, Math.hypot(e.clientX - from[0], e.clientY - from[1]) / 110);
    stretch(k);
    if (k === 1) popOff();
  });
  const letGo = () => { if (from) { from = null; demo.classList.remove('is-held'); stretch(0); } };
  plunk.addEventListener('pointerup', letGo);
  plunk.addEventListener('pointercancel', letGo);

  pull.addEventListener('click', e => {
    if (e.detail > 1) return; // the second click of a double-click on Put It Back
    if (still.matches) return popOff();
    demo.classList.add('is-held');
    stretch(.9);
    setTimeout(popOff, 260);
  });
  hotspot.addEventListener('click', () => {
    show('asked');
    if (document.activeElement === document.body) caption.tabIndex = -1, caption.focus({ preventScroll: true });
    setTimeout(() => show('done'), 1700);
  });
  const putBack = () => {
    demo.classList.remove('is-off');
    show('stuck');
    if (!still.matches) lifted.animate([{ transform: 'translateY(-60px)', opacity: 0 }, { transform: 'none', opacity: 1 }], { duration: 260, easing: 'cubic-bezier(.3, 1.4, .5, 1)' });
  };
  again.addEventListener('click', putBack);
  finish.addEventListener('click', putBack);

  demo.classList.add('is-live');
  show('stuck');
  // One small tug, so that people see that it can be pulled.
  if (!still.matches) timer = setTimeout(() => {
    demo.classList.add('is-hinting');
    timer = setTimeout(() => demo.classList.remove('is-hinting'), 380);
  }, 1100);
}

// What's stuck? One case at a time.
{
  const box = document.querySelector('.cases'), cases = [...box.children];
  const tabs = document.createElement('div'), panels = document.createElement('div');
  tabs.className = 'tabs';
  tabs.setAttribute('role', 'tablist');
  tabs.setAttribute('aria-label', "What's stuck?");
  panels.className = 'panels';
  const buttons = cases.map(item => {
    const button = document.createElement('button');
    button.type = 'button';
    button.id = item.id + '-tab';
    button.textContent = item.dataset.tab;
    button.setAttribute('role', 'tab');
    button.setAttribute('aria-controls', item.id);
    item.setAttribute('role', 'tabpanel');
    item.setAttribute('aria-labelledby', button.id);
    item.tabIndex = 0;
    tabs.append(button);
    return button;
  });
  const choose = (index, focus) => {
    buttons.forEach((button, i) => {
      button.setAttribute('aria-selected', String(i === index));
      button.tabIndex = i === index ? 0 : -1;
      cases[i].hidden = i !== index;
    });
    if (focus) buttons[index].focus();
  };
  buttons.forEach((button, i) => button.addEventListener('click', () => choose(i)));
  const wide = matchMedia('(min-width: 901px)');
  const turn = () => tabs.setAttribute('aria-orientation', wide.matches ? 'vertical' : 'horizontal');
  wide.addEventListener('change', turn);
  turn();
  tabs.addEventListener('keydown', e => {
    const now = buttons.indexOf(document.activeElement), last = buttons.length - 1;
    const next = { ArrowDown: now + 1, ArrowRight: now + 1, ArrowUp: now - 1, ArrowLeft: now - 1, Home: 0, End: last }[e.key];
    if (next === undefined) return;
    e.preventDefault();
    choose(next < 0 ? last : next > last ? 0 : next, true);
  });
  panels.append(...cases);
  const side = document.createElement('div');
  side.className = 'side';
  side.append(tabs, document.querySelector('.ways'));
  box.append(side, panels);
  box.classList.add('has-tabs');
  const linked = cases.findIndex(item => '#' + item.id === location.hash);
  choose(Math.max(0, linked));
}

// Copy the commands.
{
  const button = document.querySelector('.copy'), code = document.querySelector('pre code');
  if (navigator.clipboard) {
    button.hidden = false;
    button.setAttribute('aria-live', 'polite');
    button.addEventListener('click', async () => {
      try { await navigator.clipboard.writeText(code.textContent); button.textContent = 'Copied'; }
      catch { getSelection().selectAllChildren(code); button.textContent = 'Press ⌘C'; }
      setTimeout(() => { button.textContent = 'Copy'; }, 2000);
    });
  }
}

// Reports. The page has no server: GitHub opens with everything filled in, and the person sends it there.
{
  const box = document.querySelector('.paperwork'), form = box.querySelector('form'), outcome = box.querySelector('.outcome');
  const $ = id => form.querySelector('#r-' + id), text = id => $(id).value.trim();
  const parts = { bug: form.querySelector('.for-bug'), idea: form.querySelector('.for-idea') };
  const kind = () => form.elements.kind.value;
  const fields = () => [...parts[kind()].querySelectorAll('[required]')];
  $('version').value = document.querySelector('.news summary').textContent.replace(/[^\d.]/g, '');
  box.querySelector('.without-script').hidden = true;
  form.hidden = false;

  const complain = (field, words) => {
    const id = field.id + '-wrong';
    form.querySelector('#' + id)?.remove();
    field.toggleAttribute('aria-invalid', !!words);
    const others = (field.getAttribute('aria-describedby') || '').split(' ').filter(other => other && other !== id);
    if (words) {
      field.setAttribute('aria-invalid', 'true');
      field.after(Object.assign(document.createElement('span'), { className: 'wrong', id, textContent: words }));
      others.push(id);
    }
    others.length ? field.setAttribute('aria-describedby', others.join(' ')) : field.removeAttribute('aria-describedby');
  };
  const cheer = () => { box.dataset.mood = fields().every(field => field.value.trim()) ? 'happy' : 'sorry'; };

  form.addEventListener('input', e => {
    if (e.target.name === 'kind') for (const name in parts) parts[name].hidden = name !== kind();
    else if (e.target.value.trim()) complain(e.target, '');
    outcome.textContent = '';
    cheer();
  });
  form.addEventListener('submit', e => {
    e.preventDefault();
    const empty = fields().filter(field => !field.value.trim());
    for (const field of fields()) complain(field, empty.includes(field) ? (field.tagName === 'SELECT' ? 'Choose what was stuck.' : 'Please fill this in.') : '');
    if (empty.length) return empty[0].focus();
    const short = words => { const line = words.replace(/\s+/g, ' '); return line.length > 70 ? line.slice(0, 69) + '…' : line; };
    const [title, sections] = kind() === 'bug'
      ? [text('case') + ': ' + short(text('got')), [['What was stuck?', text('case')], ['What did you do, and what did you expect?', text('expected')], ['What did Wholdit say?', text('got')], ['Versions', `Wholdit ${text('version')}, macOS ${text('macos')}`]]]
      : ['Idea: ' + short(text('problem')), [['What were you stuck on?', text('problem')], ['What would have helped?', text('idea') || 'No answer']]];
    const url = 'https://github.com/shreyascode11/Wholdit/issues/new?' + new URLSearchParams({ title, body: sections.map(([head, words]) => `### ${head}\n\n${words}`).join('\n\n') });
    if (url.length > 7500) { outcome.textContent = 'This is too long for GitHub to take over. Please shorten it a little.'; return; }
    const link = Object.assign(document.createElement('a'), { href: url, target: '_blank', rel: 'noopener' });
    link.click();
    outcome.replaceChildren('GitHub opened in a new tab. Send the report there. ', Object.assign(link, { textContent: "Didn't open? Try again" }), '.');
  });
}

// After a click on Download, the next thing people need is how to open it.
{
  const box = document.querySelector('#open-it');
  document.querySelector('#download').addEventListener('click', () => {
    box.classList.add('is-next');
    box.querySelector('.started').textContent = 'Wholdit is downloading. Here is what to do next.';
    box.scrollIntoView({ behavior: still.matches ? 'auto' : 'smooth', block: 'start' });
    box.querySelector('h3').focus({ preventScroll: true });
  });
}
