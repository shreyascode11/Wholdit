'use strict';
const still = matchMedia('(prefers-reduced-motion: reduce)');

// Pictures and the film: a shape stands in until they are here. Without them, their description does.
for (const picture of document.querySelectorAll('.window picture')) {
  const img = picture.querySelector('img');
  const ready = () => { picture.classList.remove('is-loading'); picture.classList.add('is-ready'); };
  const broken = () => {
    picture.classList.remove('is-loading');
    picture.classList.add('is-broken');
    img.hidden = true;
    picture.append(Object.assign(document.createElement('span'), { className: 'instead', textContent: img.alt }));
  };
  if (img.complete && img.naturalWidth) ready();
  else {
    picture.classList.add('is-loading');
    img.addEventListener('load', ready, { once: true });
    img.addEventListener('error', broken, { once: true });
    if (img.complete && img.currentSrc) broken(); // it failed before this script was here
  }
}
{
  const film = document.querySelector('.film'), still = new Image(), done = () => film.classList.remove('is-loading');
  film.classList.add('is-loading');
  still.onload = still.onerror = done;
  still.src = film.querySelector('video').getAttribute('poster');
  film.querySelector('source').addEventListener('error', () => { film.querySelector('.hint').textContent = "The film didn't load. The steps say the same."; });
}

// How often something was pulled off, the message at the top included. The wall shows it.
const unstuck = new Set();
let onUnstuck = () => {};
const free = id => { unstuck.add(id); onUnstuck(); };
const flyOff = thing => (still.matches
  ? thing.animate({ opacity: [1, 0] }, { duration: 200 })
  : thing.animate([
      { transform: 'none', opacity: 1 },
      { transform: 'translate(30px, -110px) rotate(7deg)', opacity: 1, offset: .45 },
      { transform: 'translate(90px, -260px) rotate(16deg)', opacity: 0 },
    ], { duration: 520, easing: 'cubic-bezier(.3, 0, .6, 1)' })).finished;
const stickOn = thing => still.matches || thing.animate([{ transform: 'translateY(-60px)', opacity: 0 }, { transform: 'none', opacity: 1 }], { duration: 260, easing: 'cubic-bezier(.3, 1.4, .5, 1)' });

// The message that is stuck. Pull it off with the plunger, or with the button.
{
  const demo = document.querySelector('.demo'), $ = s => demo.querySelector(s);
  const plunk = $('.plunk'), lifted = $('.lifted'), hotspot = $('.quit'), finish = $('.finish'), pull = $('.pull'), again = $('.again'), caption = $('.caption'), by = document.querySelector('.by');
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
    const answer = step === 'stuck' ? 'By what?' : 'By Preview.'; // the headline gets its answer, too
    if (by.textContent !== answer) {
      by.textContent = answer;
      if (!still.matches) by.animate([{ transform: 'scale(.94, .7)' }, { transform: 'none' }], { duration: 380, easing: 'cubic-bezier(.3, 1.7, .5, 1)' });
    }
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
    free('drive');
    await flyOff(lifted);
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
    unstuck.delete('drive');
    onUnstuck();
    stickOn(lifted);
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

// What's stuck? Pull things off the wall: with Plunk, or with a click on them.
{
  const wall = document.querySelector('.wall'), items = [...wall.querySelectorAll('.stuck')];
  const score = wall.querySelector('.score'), count = wall.querySelector('.count'), reset = wall.querySelector('.reset');
  const hopper = document.createElement('div');
  const wear = (svg, mood) => { hopper.replaceChildren(svg.cloneNode(true)); hopper.dataset.mood = mood; };
  hopper.className = 'hopper';
  hopper.setAttribute('aria-hidden', 'true');
  let at = items[0], from = null, isBusy = false;

  const isOff = item => item.classList.contains('is-off');
  // Nobody should hear the answer while it is still covered.
  const cover = (item, isCovered) => {
    item.classList.toggle('is-off', !isCovered);
    item.querySelector('.spot > .window').toggleAttribute('aria-hidden', isCovered);
    if (isCovered) item.querySelector('.spot > .window').setAttribute('aria-hidden', 'true');
  };
  const place = () => {
    const spot = at ? at.querySelector('.spot') : score;
    const x = spot.offsetLeft + (at ? spot.offsetWidth / 2 : 72), y = spot.offsetTop + (at ? 0 : -8);
    hopper.style.transform = `translate(${x}px, ${y}px)`;
  };
  const goTo = item => { if (!from && !isBusy && !isOff(item)) { at = item; place(); } };
  const stretch = k => { hopper.style.setProperty('--k', k); at.querySelector('.cover').style.setProperty('--k', k); };
  const release = () => { from = null; hopper.classList.remove('is-held'); hopper.style.setProperty('--k', 0); at?.querySelector('.cover').style.removeProperty('--k'); };

  const popOff = async item => {
    if (isOff(item)) return;
    const spot = item.querySelector('.spot'), answer = spot.querySelector('.window img'), hadFocus = spot.contains(document.activeElement);
    // What flies away is a copy, so the answer is there at once.
    const copy = document.createElement('div'), front = spot.querySelector('.cover').cloneNode(true);
    front.removeAttribute('id');
    copy.className = 'flying';
    copy.append(front);
    spot.append(copy);
    release();
    cover(item, false);
    if (hadFocus) answer.focus({ preventScroll: true });
    const index = items.indexOf(item), next = [...items.slice(index), ...items.slice(0, index)].find(other => !isOff(other));
    at = next ?? null;
    free(item.id);
    place();
    await flyOff(copy);
    copy.remove();
  };
  const tug = item => {
    if (isBusy || isOff(item)) return;
    goTo(item);
    if (still.matches) return popOff(item);
    isBusy = true;
    hopper.classList.add('is-held');
    stretch(.9);
    setTimeout(() => { isBusy = false; popOff(item); }, 260);
  };

  for (const item of items) {
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'peel';
    button.textContent = `Pull it off: ${item.querySelector('h3').textContent}`;
    button.addEventListener('click', () => tug(item));
    button.addEventListener('focus', () => goTo(item));
    button.addEventListener('pointerenter', e => { if (e.pointerType === 'mouse') goTo(item); });
    item.querySelector('.cover').id = `${item.id}-cover`;
    button.setAttribute('aria-describedby', `${item.id}-cover`);
    item.querySelector('.cover').before(button);
    item.querySelector('.window img').tabIndex = -1;
    cover(item, true);
  }
  hopper.addEventListener('pointerdown', e => {
    if (!at || isBusy || e.button) return;
    e.preventDefault();
    from = [e.clientX, e.clientY];
    hopper.classList.add('is-held');
    hopper.setPointerCapture(e.pointerId);
  });
  hopper.addEventListener('pointermove', e => {
    if (!from) return;
    const k = Math.min(1, Math.hypot(e.clientX - from[0], e.clientY - from[1]) / 110);
    stretch(k);
    if (k === 1) popOff(at);
  });
  const letGo = () => { if (from) release(); };
  hopper.addEventListener('pointerup', letGo);
  hopper.addEventListener('pointercancel', letGo);
  reset.addEventListener('click', () => {
    for (const item of items) if (isOff(item)) { cover(item, true); unstuck.delete(item.id); stickOn(item.querySelector('.cover')); }
    at = items[0];
    onUnstuck();
    place();
    items[0].querySelector('.peel').focus();
  });

  onUnstuck = () => {
    const all = items.length + 1, done = unstuck.size, isAll = !at && done === all;
    count.textContent = isAll ? `All ${all} unstuck. Your Mac next?` : `${done}\u00a0of\u00a0${all} unstuck` + (at ? '' : '. One is left at the top.');
    reset.hidden = !items.some(isOff);
    if (at) wear(document.querySelector('.demo .plunk svg'), 'calm');
    else { wear(document.querySelector('#report-it .clerk svg'), 'happy'); hopper.querySelector('svg').removeAttribute('class'); }
  };
  document.querySelector('#stuck .lead').append(' Pull one off, or just click it.');
  wall.append(hopper);
  wall.classList.add('is-live');
  onUnstuck();
  place();
  new ResizeObserver(place).observe(wall);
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

// The page has no server: GitHub opens with everything filled in, and the person sends it there.
// When an AI assistant filled the form in, it gets told what happened, too.
const tell = (e, words) => { if (e.agentInvoked) e.respondWith(Promise.resolve(words)); };
const NOT_SENT = 'GitHub opened in a new tab with everything filled in. Nothing is sent until the person presses the button there.';
const openOnGitHub = (title, body, outcome, words) => {
  const url = 'https://github.com/shreyascode11/Wholdit/issues/new?' + new URLSearchParams(body ? { title, body } : { title });
  if (url.length > 7500) { outcome.textContent = 'This is too long for GitHub to take over. Please shorten it a little.'; return; }
  const link = Object.assign(document.createElement('a'), { href: url, target: '_blank', rel: 'noopener' });
  link.click();
  outcome.replaceChildren(words + ' ', Object.assign(link, { textContent: "Didn't open? Try again" }), '.');
};

// Reports
{
  const box = document.querySelector('#report-it'), form = box.querySelector('form'), outcome = box.querySelector('.outcome');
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
    if (empty.length) { tell(e, 'Not filled in yet: ' + empty.map(field => field.name).join(', ')); return empty[0].focus(); }
    const short = words => { const line = words.replace(/\s+/g, ' '); return line.length > 70 ? line.slice(0, 69) + '…' : line; };
    const [title, sections] = kind() === 'bug'
      ? [text('case') + ': ' + short(text('got')), [['What was stuck?', text('case')], ['What did you do, and what did you expect?', text('expected')], ['What did Wholdit say?', text('got')], ['Versions', `Wholdit ${text('version')}, macOS ${text('macos')}`]]]
      : ['Idea: ' + short(text('problem')), [['What were you stuck on?', text('problem')], ['What would have helped?', text('idea') || 'No answer']]];
    openOnGitHub(title, sections.map(([head, words]) => `### ${head}\n\n${words}`).join('\n\n'), outcome, 'GitHub opened in a new tab. Send the report there.');
    tell(e, outcome.querySelector('a') ? NOT_SENT : outcome.textContent);
  });
}

// Ratings: the same way, with the stars in the title. scripts/build-site.py counts them.
{
  const box = document.querySelector('#rate-it'), form = box.querySelector('form'), verdict = form.querySelector('.verdict'), clerk = box.querySelector('.clerk');
  const words = ['', "It didn't help", 'Not great', "It's okay", 'Good', 'It got me unstuck'];
  const wear = mood => { box.dataset.mood = mood; clerk.replaceChildren(document.querySelector(mood === 'calm' ? '.demo .plunk svg' : '#report-it .clerk svg').cloneNode(true)); };
  const say = (text, isWrong) => { verdict.replaceChildren(...[text].flat()); verdict.classList.toggle('wrong', isWrong); };
  box.querySelector('.without-script').hidden = true;
  form.hidden = false;
  wear('calm');
  form.addEventListener('change', e => {
    if (e.target.name !== 'stars') return;
    const stars = +e.target.value;
    wear(stars > 3 ? 'happy' : stars < 3 ? 'sorry' : 'calm');
    say(stars > 3 ? `${stars} of 5. ${words[stars]}.` : [`${stars} of 5. ${words[stars]}. `, Object.assign(document.createElement('a'), { href: '#report', textContent: 'Tell what went wrong' }), ', so it can be fixed.'], false);
    form.querySelector('.outcome').textContent = '';
  });
  form.addEventListener('submit', e => {
    e.preventDefault();
    const stars = form.elements.stars.value;
    if (!stars) { say('Please choose from 1 to 5 stars.', true); tell(e, 'Choose from 1 to 5 stars first.'); return form.elements.stars[0].focus(); }
    openOnGitHub(`Rating: ${stars} of 5`, form.querySelector('#s-words').value.trim(), form.querySelector('.outcome'), 'GitHub opened in a new tab. Send your rating there. Thank you!');
    tell(e, form.querySelector('.outcome a') ? NOT_SENT : form.querySelector('.outcome').textContent);
  });
}

// Questions: every word that is typed has to be in the question or its answer.
{
  const box = document.querySelector('.finder'), field = box.querySelector('input'), found = box.querySelector('.found');
  const groups = [...document.querySelectorAll('.group')], all = groups.flatMap(group => [...group.querySelectorAll('details')]);
  const plain = text => text.toLowerCase().replace(/[’‘]/g, "'");
  const texts = new Map(all.map(item => [item, plain(`${item.textContent} ${item.dataset.words ?? ''}`)]));
  box.hidden = false;
  // The page shows only the topics, and a click opens one. A search opens those with an answer.
  const arrange = () => {
    for (const group of groups) {
      const count = group.querySelectorAll('details:not([hidden])').length;
      group.open = field.value.trim() !== '';
      group.querySelector('.count').textContent = count === 1 ? '1 question' : `${count} questions`;
    }
  };
  field.addEventListener('input', () => {
    const words = plain(field.value).split(/[\s?,.!]+/).filter(Boolean), hits = all.filter(item => words.every(word => texts.get(item).includes(word)));
    for (const item of all) { item.hidden = !hits.includes(item); item.open = words.length > 0 && hits.length === 1 && hits[0] === item; }
    for (const group of groups) group.hidden = !group.querySelector('details:not([hidden])');
    arrange();
    if (!words.length) found.textContent = '';
    else if (hits.length) found.textContent = hits.length === 1 ? '1 answer' : `${hits.length} answers`;
    else found.replaceChildren('Nothing about that yet. ', Object.assign(document.createElement('a'), { href: 'https://github.com/shreyascode11/Wholdit/issues/new?' + new URLSearchParams({ title: 'Question: ' + field.value.trim().slice(0, 200) }), target: '_blank', rel: 'noopener', textContent: 'Ask it on GitHub' }), '.');
  });
  // A link to a question opens it.
  const openLinked = () => { const item = all.find(item => item.id && '#' + item.id === location.hash); if (item) { if (item.hidden) { field.value = ''; field.dispatchEvent(new Event('input')); } item.closest('.group').open = item.open = true; item.scrollIntoView(); } };
  addEventListener('hashchange', openLinked);
  openLinked();
}

// After a click on Download, the next thing people need is how to open it. The film plays, and the step it shows lights up.
{
  const box = document.querySelector('#open-it'), film = box.querySelector('video'), steps = [...box.querySelectorAll('.steps li')];
  const mark = () => {
    const now = film.ended ? -1 : film.currentTime, end = +steps.at(-1).dataset.until;
    steps.forEach((step, i) => step.classList.toggle('is-now', now >= +step.dataset.at && now < +(steps[i + 1]?.dataset.at ?? end)));
  };
  for (const event of ['timeupdate', 'seeked', 'ended']) film.addEventListener(event, mark);
  const isMac = /Mac/.test(navigator.platform) && navigator.maxTouchPoints < 2; // an iPad says it's a Mac
  for (const hint of document.querySelectorAll('.elsewhere')) hint.hidden = isMac;
  for (const words of document.querySelectorAll('.on-mac')) words.hidden = !isMac;
  for (const button of document.querySelectorAll('[data-download]')) button.addEventListener('click', () => {
    if (!isMac) return;
    box.classList.add('is-next');
    box.querySelector('.started').textContent = 'Wholdit is downloading. Here is what to do next.';
    box.scrollIntoView({ behavior: still.matches ? 'auto' : 'smooth', block: 'start' });
    box.querySelector('h3').focus({ preventScroll: true });
    if (!still.matches) film.play().catch(() => {}); // the browser may say no. Then there is still the play button
  });
}

// For AI assistants in the browser (WebMCP): two questions they can ask this page. Both only read. Most browsers don't have this yet.
if (document.modelContext?.registerTool) {
  const answers = [...document.querySelectorAll('.group details')].map(item => ({
    question: item.querySelector('summary').textContent, answer: [...item.querySelectorAll('p')].map(p => p.textContent).join(' '), more: item.dataset.words ?? '' }));
  const small = new Set('a an and are be by can do does for from how i in is it my of on or the to what when where which who why will with wholdit mac'.split(' '));
  const wordsOf = text => text.toLowerCase().split(/[^a-z0-9]+/).filter(word => word && !small.has(word));
  const tools = [{
    name: 'find_answer',
    description: 'Finds answers about Wholdit, a free Mac app that names what is holding a drive, a file or a port: what it does, installing, safety, privacy, and who makes it.',
    inputSchema: { type: 'object', properties: { question: { type: 'string', description: 'The question, in English' } }, required: ['question'] },
    execute: async ({ question }) => {
      const asked = [...new Set(wordsOf(String(question)))];
      const best = answers.map(a => {
        const title = wordsOf(`${a.question} ${a.more}`), all = wordsOf(a.answer);
        return [asked.reduce((sum, word) => sum + (title.includes(word) ? 3 : all.includes(word) ? 1 : 0), 0), a];
      }).filter(([points]) => points > 0).sort((a, b) => b[0] - a[0]).slice(0, 3);
      return best.length ? best.map(([, a]) => `${a.question}\n${a.answer}`).join('\n\n') : 'This page has no answer to that. The person can ask it on https://github.com/shreyascode11/Wholdit/issues';
    },
  }, {
    name: 'get_download',
    description: 'Says how to get Wholdit: the newest version, the download address, which Macs it runs on, and the steps to open it the first time.',
    inputSchema: { type: 'object', properties: {} },
    execute: async () => [
      document.querySelector('.release').textContent.trim(), 'Download: ' + document.querySelector('[data-download]').href,
      ...[...document.querySelectorAll('#get .facts div')].map(row => `${row.querySelector('dt').textContent}: ${row.querySelector('dd').textContent}`),
      ...[...document.querySelectorAll('#steps li')].map((step, i) => `Step ${i + 1}: ${step.textContent.replace(step.querySelector('.on-mac')?.textContent ?? '', '').trim()}`)].join('\n'),
  }];
  for (const tool of tools) Promise.resolve(document.modelContext.registerTool({ ...tool, annotations: { readOnlyHint: true } })).catch(() => {});
}
