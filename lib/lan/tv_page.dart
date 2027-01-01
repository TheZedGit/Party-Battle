const tvPage = r'''
<!doctype html>
<html lang="el">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="dark">
<title>Party Battle · Προβολή TV</title>
<style nonce="__NONCE__">
  :root { font-family: system-ui, sans-serif; color: #faf8ff; background: #120e21;
    --violet: #bd9bff; --accent: var(--violet); --muted: #d3cae5; }
  * { box-sizing: border-box; }
  body { margin: 0; min-height: 100vh; padding: 5vh 5vw;
    background: radial-gradient(ellipse at 50% 0%, #31234c, #120e21 68%); }
  [hidden] { display: none !important; }
  header { display: flex; justify-content: space-between; align-items: center;
    gap: 1rem; margin-bottom: 4vh; }
  .brand { margin: 0; font-size: clamp(1.2rem, 3.2vh, 3rem); font-weight: 850;
    color: #fff; letter-spacing: -.04em; }
  #status { color: var(--muted); font-size: clamp(1rem, 2.5vh, 2.3rem);
    text-align: right; }
  #status::before { content: '● '; color: var(--accent); }
  #status[data-offline]::before { color: #ff9277; }
  #notice { text-align: center; padding: 11vh 0; }
  #notice h1 { font-size: clamp(1.4rem, 5vh, 4rem); margin: 0 0 2vh; }
  #notice p { color: var(--muted); font-size: clamp(1rem, 3.6vh, 3rem); }
  #code { display: inline-block; font: 800 clamp(2.2rem, 14vh, 11rem)/1 system-ui;
    letter-spacing: .12em; font-variant-numeric: tabular-nums; color: var(--accent); }
  #game { margin: 0; font-size: clamp(1.5rem, 6vh, 5rem); line-height: 1.15;
    overflow-wrap: anywhere; }
  .title { display: flex; justify-content: space-between; align-items: baseline; gap: 2vw; }
  #round { margin: 0; color: var(--muted); white-space: nowrap; font-weight: 750;
    font-size: clamp(1.2rem, 4.5vh, 4rem); font-variant-numeric: tabular-nums; }
  #phase { margin: .75vh 0 3vh; color: var(--accent); font-weight: 700;
    font-size: clamp(1.2rem, 4vh, 3.5rem); overflow-wrap: anywhere; }
  .teams { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 2vw; }
  .team { border: .4vh solid #483963; border-radius: 2vh; background: #241e36;
    padding: 2.3vh 2vw; min-width: 0; }
  #team-0 { --team-color: #ffca58; grid-column: 1; }
  #team-1 { --team-color: #66e5c2; grid-column: 2; }
  .team[data-active] { border-color: var(--team-color); background: #322547; }
  .team-name { font-size: clamp(1.2rem, 4vh, 3.5rem); font-weight: 750;
    overflow-wrap: anywhere; }
  .symbol { color: var(--team-color); margin-right: .4em; }
  .score { margin: .5vh 0 0; font-size: clamp(2.4rem, 9.5vh, 8rem);
    color: var(--team-color); font-weight: 850; line-height: 1;
    font-variant-numeric: tabular-nums; }
  .center { text-align: center; padding-top: 2.5vh; }
  #time { display: inline-flex; align-items: center; gap: .16em;
    border: .55vh solid var(--violet); border-radius: 8vh; background: #241e36;
    font-size: min(19vh, 18vw); line-height: 1; padding: .6vh 3vw;
    font-weight: 850; font-variant-numeric: tabular-nums; letter-spacing: -.05em; }
  #time[data-urgent] { border-color: #ffca58; color: #ffca58; }
  #time[data-urgent]::before { content: ''; width: .22em; height: .22em;
    background: currentColor; transform: rotate(45deg); }
  #turn, #prompt, #paused { margin: 1vh 0 0; font-size: clamp(1.2rem, 4vh, 3.5rem);
    overflow-wrap: anywhere; }
  #turn { color: var(--muted); }
  #prompt { font-weight: 750; }
  #paused { color: #ffca58; font-weight: 750; }
  #list { min-width: 0; text-align: center; }
  #list p { margin: 0; overflow-wrap: anywhere; }
  #list-title { font-size: clamp(1.1rem, 3.6vh, 3.2rem); font-weight: 750; }
  .end { margin: 1.2vh 0 !important; color: var(--accent); font-weight: 750;
    font-size: clamp(1rem, 2.9vh, 2.6rem); }
  #list ul { list-style: none; margin: 0; padding: 0; }
  #list li { display: flex; align-items: center; gap: 1vw; margin: .8vh 0;
    border: .3vh solid #483963; border-radius: 1.4vh; background: #241e36;
    padding: 1vh 1.4vw; text-align: left; font-weight: 750;
    font-size: clamp(1.1rem, 3.5vh, 3.1rem); line-height: 1.2; }
  #list li .label { flex: 1; min-width: 0; overflow-wrap: anywhere; }
  #list li .value { color: var(--muted); text-align: right; }
  #list li .right { color: #66e5c2; }
  #list li .wrong { color: #ff9277; }
  @media (min-width: 541px) {
    #board[data-list] { display: grid; grid-template-columns: minmax(0, 1.9fr) minmax(0, 1fr);
      grid-template-rows: auto auto auto 1fr; column-gap: 3vw; }
    #board[data-list] .title, #board[data-list] #phase { grid-column: 1 / 3; }
    #board[data-list] #phase { margin-bottom: 2vh; }
    #board[data-list] #list { grid-column: 1; grid-row: 3 / 5; }
    #board[data-list] .center { grid-column: 2; grid-row: 3; padding: 0 0 2vh; }
    #board[data-list] .teams { grid-column: 2; grid-row: 4; align-content: start;
      grid-template-columns: minmax(0, 1fr); }
    #board[data-list] .team { grid-column: 1; padding: 1.4vh 1.4vw; }
    #board[data-list] .team-name, #board[data-list] #turn { font-size: clamp(1rem, 3vh, 2.7rem); }
    #board[data-list] .score { font-size: clamp(1.8rem, 6vh, 5.4rem); }
    #board[data-list] #time { font-size: min(12vh, 9vw); padding: .6vh 2vw; }
  }
  @media (max-width: 540px) and (orientation: portrait) {
    .team-name { font-size: clamp(1rem, 3vh, 1.7rem); }
  }
</style>
</head>
<body>
<header>
  <p class="brand">Party Battle</p>
  <div id="status" role="status">Σύνδεση…</div>
</header>
<main>
  <section id="notice">
    <h1 id="notice-title">Σύνδεση με τον Host</h1>
    <output id="code" hidden></output>
    <p id="notice-help"></p>
  </section>
  <section id="board" hidden>
    <div class="title"><h1 id="game"></h1><p id="round" hidden></p></div>
    <p id="phase" hidden></p>
    <div class="teams" id="teams" hidden>
      <div class="team" id="team-0">
        <div class="team-name"><span class="symbol" id="symbol-0" aria-hidden="true">▲</span><span id="name-0"></span></div>
        <p class="score" id="score-0"></p>
      </div>
      <div class="team" id="team-1">
        <div class="team-name"><span class="symbol" id="symbol-1" aria-hidden="true">●</span><span id="name-1"></span></div>
        <p class="score" id="score-1"></p>
      </div>
    </div>
    <div class="center">
      <div id="time" role="timer" hidden></div>
      <p id="paused" hidden>Σε παύση</p>
      <p id="turn" hidden></p>
      <p id="prompt" hidden></p>
    </div>
    <div id="list" hidden>
      <p id="list-title"></p>
      <p class="end" id="list-start"><span aria-hidden="true">▲ </span><span id="list-top"></span></p>
      <ul id="list-items"></ul>
      <p class="end" id="list-end"><span aria-hidden="true">▼ </span><span id="list-bottom"></span></p>
    </div>
  </section>
</main>
<script nonce="__NONCE__">
(function () {
  'use strict';
  var accents = {
    'Rapid Quiz': '#ffca58', 'Wordplay': '#bd9bff', 'Head Guess': '#71d6fa',
    'Ten Seconds': '#ff9277', 'Charades': '#ff9bcd', 'Word Rush': '#66e5c2',
    'Popular Answer': '#a6db76', 'Rank It': '#91adff'
  };
  var stream = null;
  var lastSignal = 0;
  var pairingCode = '';
  var approved = false;
  var stopped = false;
  var polling = false;
  function get(id) { return document.getElementById(id); }
  function show(id, value) {
    get(id).textContent = value;
    get(id).hidden = value === '';
  }
  function status(label, offline) {
    get('status').textContent = label;
    if (offline) get('status').setAttribute('data-offline', '');
    else get('status').removeAttribute('data-offline');
  }
  function notice(title, help, code) {
    get('board').hidden = true;
    get('notice').hidden = false;
    show('notice-title', title);
    show('notice-help', help);
    show('code', code || '');
  }
  function cell(row, name, value) {
    var part = document.createElement('span');
    part.className = name;
    part.textContent = value;
    row.appendChild(part);
    return part;
  }
  function showList(list) {
    get('list').hidden = !list;
    get('list-items').textContent = '';
    if (!list) {
      get('board').removeAttribute('data-list');
      return;
    }
    get('board').setAttribute('data-list', '');
    get('list-title').textContent = list.title;
    get('list-top').textContent = list.top;
    get('list-bottom').textContent = list.bottom;
    get('list-start').hidden = !list.top;
    get('list-end').hidden = !list.bottom;
    for (var i = 0; i < list.items.length; i++) {
      var item = list.items[i];
      var row = document.createElement('li');
      if (typeof item.right === 'boolean') {
        cell(row, item.right ? 'right' : 'wrong', item.right ? '✓' : '✗')
          .setAttribute('aria-label', list.top
            ? (item.right ? 'Σωστή θέση' : 'Λάθος θέση')
            : (item.right ? 'Βρέθηκε' : 'Δεν βρέθηκε'));
      }
      cell(row, 'label', item.label);
      if (item.value) cell(row, 'value', item.value);
      get('list-items').appendChild(row);
    }
  }
  function render(state) {
    lastSignal = Date.now();
    approved = true;
    status('Συνδεδεμένη TV', false);
    document.documentElement.style.setProperty('--accent',
      Object.prototype.hasOwnProperty.call(accents, state.game) ? accents[state.game] : '#bd9bff');
    get('notice').hidden = true;
    get('board').hidden = false;
    show('game', state.game || 'Party Battle');
    show('phase', state.phase);
    show('round', state.round || '');
    get('teams').hidden = state.teams.length === 0;
    for (var i = 0; i < 2; i++) {
      var picked = /^([★◆●▲■✚]) (.+)$/.exec(state.teams[i] || '');
      show('symbol-' + i, picked ? picked[1] : ['▲', '●'][i]);
      show('name-' + i, picked ? picked[2] : state.teams[i] || '');
      show('score-' + i, typeof state.scores[i] === 'number' ? String(state.scores[i]) : '');
      get('team-' + i).hidden = typeof state.teams[i] !== 'string';
      if (state.active === i) get('team-' + i).setAttribute('data-active', '');
      else get('team-' + i).removeAttribute('data-active');
    }
    var seconds = state.seconds;
    function twoDigits(value) { return value < 10 ? '0' + value : String(value); }
    show('time', seconds === null ? '' :
      twoDigits(Math.floor(seconds / 60)) + ':' + twoDigits(seconds % 60));
    if (seconds !== null && seconds <= 5 && !state.paused) get('time').setAttribute('data-urgent', '');
    else get('time').removeAttribute('data-urgent');
    get('paused').hidden = !state.paused;
    show('turn', state.teams[state.active] ? 'Παίζουν οι ' + state.teams[state.active] : '');
    show('prompt', state.prompt || '');
    showList(state.board);
  }
  function offline() {
    status('Εκτός σύνδεσης', true);
    if (approved) {
      show('prompt', '');
      show('time', '');
      showList(null);
    }
    notice('Χάθηκε η σύνδεση', 'Αναμονή νέου σήματος από τον Host…');
  }
  function waiting() {
    lastSignal = Date.now();
    status('Αναμονή έγκρισης', false);
    notice('Έγκριση προβολής', 'Σύγκρινε τον κωδικό με αυτόν που βλέπει ο Host.', pairingCode);
  }
  function request(method, path, done) {
    var xhr = new XMLHttpRequest();
    xhr.open(method, path);
    xhr.timeout = 2000;
    if (method === 'POST') xhr.setRequestHeader('X-Party-Battle-TV', '1');
    xhr.onload = function () { done(xhr.status, xhr.responseText); };
    xhr.onerror = xhr.ontimeout = function () { done(0, ''); };
    xhr.send();
  }
  function poll() {
    if (stopped || polling || (stream && Date.now() - lastSignal < 2500)) return;
    polling = true;
    request('GET', '/state', function (result, body) {
      polling = false;
      if (result === 200) {
        render(JSON.parse(body));
        openStream();
      } else if (result === 403 && !approved) {
        waiting();
      } else if (result === 401 || result === 403) {
        stopped = true;
        if (stream) stream.close();
        show('prompt', '');
        show('time', '');
        showList(null);
        status('Εκτός σύνδεσης', true);
        notice('Η σύνδεση τερματίστηκε', 'Άνοιξε ξανά τη διεύθυνση που δείχνει ο Host.');
      }
    });
  }
  var tryStream = true;
  function openStream() {
    if (stream || !tryStream || !window.EventSource) return;
    stream = new EventSource('/events');
    stream.onmessage = function (event) { render(JSON.parse(event.data)); };
    stream.onerror = function () {
      if (stream) stream.close();
      stream = null;
      tryStream = false;
      poll();
    };
  }
  function pair() {
    request('POST', '/pair', function (result, body) {
      if (result !== 200) {
        status('Εκτός σύνδεσης', true);
        notice('Δεν έγινε σύνδεση', 'Έλεγξε τη διεύθυνση και άνοιξε ξανά τη σελίδα.');
        return;
      }
      var pairing = JSON.parse(body);
      pairingCode = pairing.code;
      approved = pairing.approved;
      if (!approved) waiting();
      poll();
      window.setInterval(poll, 1000);
      window.setInterval(function () {
        if (stopped || Date.now() - lastSignal < 3000) return;
        offline();
        if (stream) {
          stream.close();
          stream = null;
          tryStream = false;
          poll();
        }
      }, 500);
    });
  }
  pair();
}());
</script>
</body>
</html>
''';
