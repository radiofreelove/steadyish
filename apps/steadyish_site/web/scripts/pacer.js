(() => {
  const bench = document.querySelector('#resets .bench');
  if (!bench) return;

  const key = bench.querySelector('.stage-key');
  const keyText = key ? key.querySelector('span') : null;
  const stone = bench.querySelector('.stage-stone');
  const status = bench.querySelector('#pacer-status');
  const cadence = bench.querySelector('#pacer-cadence');
  const moments = Array.from(bench.querySelectorAll('input[name="moment"]'));

  if (!key || !keyText || !status || moments.length === 0) return;

  const leadInMs = 1100;
  const labels = {
    off: key.dataset.labelOff || 'Start',
    on: key.dataset.labelOn || 'Stop',
    done: key.dataset.labelDone || 'Back to the start',
  };
  const cues = {
    in: bench.querySelector('.word-in')?.textContent?.trim() || 'Breathe in',
    more:
      bench.querySelector('.word-more')?.textContent?.trim() || 'A little more',
    out: bench.querySelector('.word-out')?.textContent?.trim() || 'Breathe out',
    rest: bench.querySelector('.word-rest')?.textContent?.trim() || 'Rest',
    done: bench.querySelector('.word-done')?.textContent?.trim() || 'Done',
  };

  let timers = [];

  const clearTimers = () => {
    for (const id of timers) clearTimeout(id);
    timers = [];
  };

  const announce = (text) => {
    status.textContent = text;
  };

  const setState = (state) => {
    key.dataset.state = state;
    key.setAttribute('aria-pressed', state === 'on' ? 'true' : 'false');
    keyText.textContent = labels[state];
  };

  const selectedMoment = () =>
    moments.find((input) => input.checked) || moments[0];

  const syncCadence = () => {
    if (!cadence) return;
    const chosen = selectedMoment();
    if (!chosen || !chosen.id.startsWith('moment-')) return;
    const id = chosen.id.slice('moment-'.length);
    const stamp = bench.querySelector(`#reset-${id} .stamp`);
    if (stamp) cadence.textContent = stamp.textContent.trim();
  };

  const readPattern = (input) => {
    let rhythm = null;
    let cycles = 0;
    for (const name of input.classList) {
      if (name.startsWith('breath-')) {
        const parts = name.slice('breath-'.length).split('-').map(Number);
        if (parts.length === 4 && parts.every(Number.isFinite)) {
          rhythm = parts;
        }
      } else if (name.startsWith('times-')) {
        const parsed = Number(name.slice('times-'.length));
        if (Number.isFinite(parsed) && parsed > 0) cycles = parsed;
      }
    }
    if (!rhythm || cycles <= 0) return null;
    return {
      phases: [
        [cues.in, rhythm[0]],
        [cues.more, rhythm[1]],
        [cues.out, rhythm[2]],
        [cues.rest, rhythm[3]],
      ],
      cycles,
    };
  };

  const stop = () => {
    clearTimers();
    setState('off');
    announce('');
  };

  const start = () => {
    clearTimers();
    const pattern = readPattern(selectedMoment());
    if (!pattern) return;

    setState('on');
    announce('');

    let elapsed = leadInMs;
    for (let cycle = 0; cycle < pattern.cycles; cycle++) {
      for (const [word, ms] of pattern.phases) {
        if (ms <= 0) continue;
        const at = elapsed;
        timers.push(setTimeout(() => announce(word), at));
        elapsed += ms;
      }
    }

    timers.push(
      setTimeout(() => {
        clearTimers();
        setState('done');
        announce(cues.done);
      }, elapsed),
    );
  };

  key.addEventListener('click', () => {
    if (key.dataset.state === 'off') {
      start();
    } else {
      stop();
    }
  });

  if (stone) {
    stone.addEventListener('click', () => {
      key.click();
    });
  }

  for (const input of moments) {
    input.addEventListener('change', () => {
      stop();
      syncCadence();
    });
  }

  syncCadence();
})();
