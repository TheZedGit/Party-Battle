import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../awake.dart';
import 'board.dart';
import 'bridge.dart';
import '../judge.dart';
import '../round_ui.dart';
import 'phases.dart';
import 'mic_lease.dart';
import 'wire.dart';

bool get _mobile =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

class LanMenu extends StatelessWidget {
  const LanMenu({super.key, this.stretch = false});
  final bool stretch;
  @override
  Widget build(BuildContext context) {
    if (!_mobile) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    Widget access(IconData icon, String name, VoidCallback onTap) =>
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            backgroundColor: scheme.surface,
            foregroundColor: scheme.onSurface,
            side: BorderSide(color: scheme.outlineVariant),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            minimumSize: const Size(48, 52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
          onPressed: onTap,
          icon: Icon(icon, color: scheme.primary, size: 21),
          label: Text(
            name,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
    final host = access(
      Icons.wifi_tethering,
      'Φιλοξενία LAN',
      () => _openHost(context),
    );
    final join = access(
      Icons.qr_code_scanner_rounded,
      'Σύνδεση',
      () => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const _JoinScreen())),
    );
    if (!stretch)
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [host, const SizedBox(width: 12), join],
      );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: LayoutBuilder(
        builder: (_, box) {
          if (box.maxWidth < 320 ||
              MediaQuery.textScalerOf(context).scale(16) > 20) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [host, const SizedBox(height: 8), join],
            );
          }
          return Row(
            children: [
              Expanded(child: host),
              const SizedBox(width: 12),
              Expanded(child: join),
            ],
          );
        },
      ),
    );
  }
}

class HostButton extends StatelessWidget {
  const HostButton({super.key});

  @override
  Widget build(BuildContext context) => !_mobile
      ? const SizedBox.shrink()
      : ListenableBuilder(
          listenable: lan,
          builder: (context, _) => lan.hosting
              ? IconButton(
                  onPressed: () => _openHost(context),
                  icon: const Icon(Icons.wifi_tethering),
                  tooltip: 'Συσκευές LAN',
                )
              : const SizedBox.shrink(),
        );
}

void _openHost(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _HostPanel(),
  );
}

class _HostPanel extends StatefulWidget {
  const _HostPanel();

  @override
  State<_HostPanel> createState() => _HostPanelState();
}

class _HostPanelState extends State<_HostPanel> {
  late Future<List<String>> _addresses = localAddresses();
  String? _ip;
  String? _error;
  bool _busy = false;

  Future<void> _perform(Future<void> Function() action, String error) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: lan,
    builder: (context, _) => SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .85,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text(
              'Φιλοξενία LAN',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            if (lan.hosting) ..._hosted(context) else _setup(),
            if (_busy) const LinearProgressIndicator(),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _setup() => FutureBuilder<List<String>>(
    future: _addresses,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      final addresses = snapshot.data ?? [];
      if (addresses.isEmpty) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Συνδέσου σε κοινό Wi-Fi και δοκίμασε ξανά.'),
            TextButton(
              onPressed: () => setState(() {
                _ip = null;
                _addresses = localAddresses();
              }),
              child: const Text('Νέος έλεγχος'),
            ),
          ],
        );
      }
      final ip = _ip ?? addresses.first;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InputDecorator(
            decoration: const InputDecoration(labelText: 'Διεύθυνση Wi-Fi'),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: ip,
                isExpanded: true,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _ip = value),
                items: [
                  for (final address in addresses)
                    DropdownMenuItem(value: address, child: Text(address)),
                ],
              ),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: lan.hybrid,
            onChanged: _busy ? null : lan.setHybrid,
            title: Text(lan.hybrid ? 'Hybrid' : 'Multi'),
            subtitle: Text(
              lan.hybrid
                  ? 'Κοινές ή ατομικές συσκευές ανά ομάδα.'
                  : 'Τα ψευδώνυμα συσκευών αντιστοιχούν στους παίκτες της ομάδας.',
            ),
          ),
          FilledButton(
            onPressed: _busy
                ? null
                : () => _perform(
                    () => lan.start(ip),
                    'Η φιλοξενία LAN δεν ξεκίνησε. Έλεγξε το Wi-Fi.',
                  ),
            child: const Text('Έναρξη φιλοξενίας'),
          ),
        ],
      );
    },
  );

  List<Widget> _hosted(BuildContext context) {
    final theme = Theme.of(context);
    final address = lan.address;
    final fingerprint = lan.fingerprint;
    final code = fingerprint.length >= 12
        ? fingerprint.substring(0, 12)
        : fingerprint;
    return [
      const Text('Σάρωση από το Party Battle σε κινητό στο ίδιο Wi-Fi.'),
      const SizedBox(height: 12),
      Center(
        child: QrImageView(
          data: 'pb1|$address|$fingerprint',
          size: 184,
          backgroundColor: Colors.white,
        ),
      ),
      const SizedBox(height: 12),
      SelectableText(address, textAlign: TextAlign.center),
      SelectableText('Κωδικός επαλήθευσης $code', textAlign: TextAlign.center),
      const Divider(),
      Text('Κινητά', style: theme.textTheme.titleLarge),
      if (lan.peers.isEmpty) const Text('Αναμονή αιτημάτων σύνδεσης.'),
      if (lan.unevenLatency)
        const Text(
          'Οι καθυστερήσεις διαφέρουν. Για το buzzer, χρησιμοποιήστε κοινή συσκευή.',
        ),
      for (final entry in lan.peers.entries) _peer(entry.key),
      const Divider(),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Προβολή TV'),
        subtitle: const Text('Χρήση μόνο σε έμπιστο Wi-Fi.'),
        value: lan.tvUrl.isNotEmpty,
        onChanged: _busy
            ? null
            : (_) =>
                  _perform(lan.toggleTv, 'Η προβολή TV δεν είναι διαθέσιμη.'),
      ),
      if (lan.tvUrl.isNotEmpty) ...[
        const Text('Άνοιξε τη διεύθυνση στον browser της TV.'),
        SelectableText(lan.tvUrl),
        for (final entry in lan.displays.entries)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('TV ${entry.value}'),
            subtitle: Text(
              lan.approvedDisplays.contains(entry.key)
                  ? 'Εγκεκριμένη'
                  : 'Αναμονή έγκρισης',
            ),
            trailing: Wrap(
              children: [
                if (!lan.approvedDisplays.contains(entry.key))
                  IconButton(
                    tooltip: 'Έγκριση TV',
                    onPressed: () => lan.approveTv(entry.key),
                    icon: const Icon(Icons.check),
                  ),
                IconButton(
                  tooltip: 'Ανάκληση TV',
                  onPressed: () => lan.revokeTv(entry.key),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
      ],
      const Divider(),
      OutlinedButton(
        onPressed: _busy
            ? null
            : () => _perform(lan.stop, 'Η φιλοξενία LAN δεν τερματίστηκε.'),
        child: const Text('Λήξη φιλοξενίας'),
      ),
    ];
  }

  Widget _peer(String id) {
    final peer = lan.peers[id]!;
    final team = peer.team;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(peer.name),
          subtitle: Text(
            team == null
                ? 'Κωδικός ${peer.code} · Αναμονή έγκρισης'
                : 'Ομάδα ${team + 1} · ${peer.shared ? 'Κοινή' : 'Ατομική'}'
                      ' · ${peer.ready
                          ? 'Έτοιμη'
                          : peer.waitingForLatency
                          ? 'Συγχρονισμός'
                          : 'Σε αναμονή'}'
                      '${peer.latencyMs == null ? '' : ' · ${peer.latencyMs} ms'}',
          ),
          trailing: IconButton(
            tooltip: 'Αποσύνδεση συσκευής',
            onPressed: () => lan.kick(id),
            icon: const Icon(Icons.close),
          ),
        ),
        if (team == null)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var index = 0; index < 2; index++) ...[
                _assignment(id, index, shared: false),
                if (lan.hybrid) _assignment(id, index, shared: true),
              ],
            ],
          ),
      ],
    );
  }

  Widget _assignment(
    String id,
    int team, {
    required bool shared,
  }) => OutlinedButton(
    onPressed: () {
      lan.assign(id, team, shared: shared);
      setState(() {
        _error = lan.peers[id]?.team == team
            ? null
            : shared
            ? 'Η ομάδα έχει ήδη κοινή συσκευή.'
            : 'Το ψευδώνυμο πρέπει να ανήκει σε παίκτη της ομάδας.';
      });
    },
    child: Text(
      'Ομάδα ${team + 1}${lan.hybrid ? (shared ? ' · Κοινή' : ' · Ατομική') : ''}',
    ),
  );
}

class _JoinScreen extends StatefulWidget {
  const _JoinScreen();

  @override
  State<_JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<_JoinScreen> with WidgetsBindingObserver {
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _freshness = Stopwatch();
  final _time = Stopwatch()..start();
  late final _mic = MicLease(() => _time.elapsed);
  PhoneClient? _client;
  (String, String, String)? _pairing;
  Timer? _signalTimer;
  Map<String, dynamic>? _state;
  String? _notice;
  bool _busy = false;
  bool _foreground = true;
  int _action = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _expectSignal() {
    _freshness
      ..reset()
      ..start();
    _signalTimer?.cancel();
    _signalTimer = Timer(lanSignalTimeout, () {
      _disconnect('Χάθηκε το σήμα. Ζήτησε ξανά έγκριση από τον Host.');
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (_foreground == foreground) return;
    _foreground = foreground;
    if (!foreground && _client != null) {
      _disconnect('Η σύνδεση διακόπηκε. Ζήτησε ξανά έγκριση από τον Host.');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    keepAwake(this, false);
    _signalTimer?.cancel();
    final client = _client;
    _client = null;
    if (client != null) unawaited(client.close());
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  String? _validatedName() {
    final name = _name.text.trim();
    if (name.isNotEmpty) return name;
    setState(() => _notice = 'Γράψε πρώτα το ψευδώνυμό σου.');
    return null;
  }

  Future<void> _scan() async {
    final name = _validatedName();
    if (name == null) return;
    final pairing = await Navigator.of(context).push<(String, String)>(
      MaterialPageRoute(builder: (_) => const _ScanScreen()),
    );
    if (!mounted || pairing == null) return;
    await _connect(name, pairing.$1, pairing.$2);
  }

  Future<void> _manual() async {
    final name = _validatedName();
    if (name == null) return;
    final address = _address.text.trim();
    if (address.isEmpty) {
      setState(
        () => _notice = 'Γράψε τη διεύθυνση Wi-Fi και τη θύρα του Host.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _notice = null;
    });
    String? fingerprint;
    try {
      fingerprint = await PhoneClient().probe(address);
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _notice = 'Ο Host δεν βρέθηκε. Έλεγξε τη διεύθυνση και το Wi-Fi.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted || fingerprint == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Επαλήθευση Host'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Σύγκρινε αυτόν τον κωδικό με αυτόν που εμφανίζει ο Host.',
            ),
            const SizedBox(height: 12),
            SelectableText(fingerprint!.substring(0, 12)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Άκυρο'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ο κωδικός ταιριάζει'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true)
      await _connect(name, address, fingerprint);
  }

  Future<void> _connect(String name, String address, String fingerprint) async {
    final client = PhoneClient();
    setState(() {
      _busy = true;
      _notice = null;
      _client = client;
      keepAwake(this, true);
      _pairing = (name, address, fingerprint);
      _action = 0;
    });
    try {
      await client.connect(
        address,
        fingerprint,
        (message) {
          if (!mounted || !_foreground || _client != client) return;
          if (message['ping'] case final int ping) {
            client.send({'type': 'pong', 'ping': ping});
            return;
          }
          if (message.containsKey('micGrant')) {
            if (_mic.accept(message)) setState(() {});
            return;
          }
          JudgePanel.enterTurn(_turn(message));
          final probe = _mic.probe(message);
          if (probe != null) client.send(probe);
          _expectSignal();
          setState(() {
            _state = message;
            _notice = null;
          });
        },
        () {
          if (!mounted || _client != client) return;
          _disconnect('Η σύνδεση με τον Host τερματίστηκε.');
        },
      );
      if (mounted && _client == client) {
        _expectSignal();
        client.send({
          'type': 'join',
          'name': name,
          'heartbeat': true,
          'judgeVersion': 2,
        });
      }
    } catch (_) {
      if (mounted && _client == client) {
        keepAwake(this, false);
        setState(() {
          _client = null;
          _state = null;
          _notice = 'Η σύνδεση απέτυχε. Έλεγξε το QR ή τον κωδικό του Host.';
        });
      }
      await client.close();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// What stays the same on this phone until another team plays.
  static Object _turn(Map<String, dynamic> state) =>
      (state['session'], state['game'], state['round'], state['active']);

  void _disconnect(String? notice) {
    JudgePanel.enterTurn(null);
    _signalTimer?.cancel();
    keepAwake(this, false);
    _mic.clear();
    final client = _client;
    setState(() {
      _client = null;
      _state = null;
      _notice = notice;
    });
    if (client != null) unawaited(client.close());
  }

  void _send(Map<String, dynamic> state, String type, [String? action]) {
    if (_state != state ||
        !_foreground ||
        _freshness.elapsed >= lanSignalTimeout)
      return;
    _client?.send({
      'type': type,
      'session': state['session'],
      'epoch': state['epoch'],
      if (action != null) ...{'id': ++_action, 'action': action},
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Σύνδεση LAN'),
      actions: [
        if (_client != null)
          IconButton(
            onPressed: _busy
                ? null
                : () {
                    _pairing = null;
                    _disconnect(null);
                  },
            icon: const Icon(Icons.link_off),
            tooltip: 'Αποσύνδεση',
          ),
      ],
    ),
    body: SafeArea(
      child: LateTapGuard(
        phase: _state?['phase'] as String? ?? '',
        seconds: _state?['seconds'] as int?,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_client == null) ...[
              const Text('Συνδέσου στο ίδιο Wi-Fi με τον Host της παρτίδας.'),
              if (_pairing case (final name, final address, final fingerprint))
                FilledButton.tonal(
                  onPressed: _busy
                      ? null
                      : () => _connect(name, address, fingerprint),
                  child: const Text('Νέο αίτημα σύνδεσης'),
                ),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                enabled: !_busy,
                maxLength: 32,
                decoration: const InputDecoration(labelText: 'Ψευδώνυμο'),
              ),
              FilledButton.icon(
                onPressed: _busy ? null : _scan,
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('Σάρωση QR'),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _address,
                enabled: !_busy,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Διεύθυνση Host',
                  hintText: '192.168.1.25:50500',
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy ? null : _manual,
                child: const Text('Χειροκίνητη σύνδεση'),
              ),
            ] else if (_state case final state?) ...[
              ..._board(context, state),
            ] else if (_notice == null)
              const Text('Αναμονή ενημέρωσης από τον Host…'),
            if (_busy) const LinearProgressIndicator(),
            if (_notice case final notice?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  notice,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
          ],
        ),
      ),
    ),
  );

  List<Widget> _board(BuildContext context, Map<String, dynamic> state) {
    final text = Theme.of(context).textTheme;
    final team = state['team'];
    if (team is! int) {
      return [
        Text('Αναμονή έγκρισης', style: text.headlineSmall),
        if (state['code'] case final String code)
          SelectableText(code, style: text.displaySmall),
        const Text('Σύγκρινε τον κωδικό με αυτόν που βλέπει ο Host.'),
      ];
    }
    final teams = (state['teams'] as List?) ?? [];
    final scores = (state['scores'] as List?) ?? [];
    final actions = (state['actions'] as List? ?? []).whereType<String>();
    final handoff = state['handoff'] == true;
    final ready = state['ready'] == true;
    final board = LanBoard.read(state['board']);
    final score = [
      for (
        var index = 0;
        index < teams.length && index < scores.length;
        index++
      )
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${teams[index]}'),
          trailing: Text('${scores[index]}', style: text.titleLarge),
          leading: state['active'] == index
              ? const Icon(Icons.play_arrow)
              : null,
        ),
    ];
    return [
      if (state['game'] case final String game when game.isNotEmpty)
        Text(game, style: text.headlineMedium),
      if (state['phase'] case final String phase when phase.isNotEmpty)
        Text(
          [
            phaseLabel(phase),
            if (state['round'] case final String round) round,
          ].join('  •  '),
          style: text.titleLarge,
        ),
      if (team >= 0 && team < teams.length) Text('Ομάδα ${teams[team]}'),
      // An order needs the room, so the scores move below it.
      if (board == null) ...score,
      if (state['seconds'] case final int seconds)
        RoundTimer(
          seconds: seconds,
          showSecondsMark: state['phase'] != 'countdown',
        ),
      if (state['paused'] == true) const Text('Σε παύση'),
      if (state['unevenLatency'] == true)
        const Text(
          'Οι καθυστερήσεις διαφέρουν. Χρησιμοποιήστε κοινή συσκευή για το buzzer.',
        ),
      if (state['prompt'] case final String prompt when prompt.isNotEmpty)
        Text(prompt, style: text.headlineSmall),
      if (board != null)
        BoardView(
          board: board,
          actions: actions,
          onAction: (action) => _send(state, 'act', action),
        ),
      const SizedBox(height: 16),
      if (handoff) ...[
        if (MediaQuery.accessibleNavigationOf(context))
          const Text(
            'Βάλε ακουστικά πριν την παραλαβή. Η επόμενη οθόνη μπορεί να περιέχει κρυφές πληροφορίες.',
          ),
        Text(
          state['role'] == 'judge'
              ? 'Δώσε το κινητό στον κριτή της ομάδας σου.'
              : state['player'] is String
              ? 'Δώσε το κινητό στον/στην ${state['player']}'
              : 'Δώσε το κινητό στον επόμενο ρόλο.',
          style: text.titleLarge,
        ),
        FilledButton(
          onPressed: () => _send(state, 'accept'),
          child: const Text('Παρέλαβα τη συσκευή'),
        ),
      ] else ...[
        if (state['calibrating'] == true)
          const Text('Μέτρηση καθυστέρησης σύνδεσης…')
        else if (!ready)
          FilledButton(
            onPressed: () => _send(state, 'ready'),
            child: const Text('Έτοιμος'),
          ),
        if (state['secret'] case final String secret when secret.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(secret, style: text.headlineSmall),
            ),
          ),
        if (state['judgeWords'] case final List words
            when _mic.valid &&
                state['game'] is String &&
                words.every((w) => w is String) &&
                state['seconds'] is int)
          JudgePanel(
            game: state['game'] as String,
            card: "${state['session']}:${state['epoch']}",
            turn: _turn(state),
            words: words.cast<String>(),
            seconds: state['seconds'] as int,
            leaseRemaining: _mic.remaining,
          ),
        if (actions.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final action in actions)
                if (board == null || !BoardView.owns(action))
                  FilledButton.tonal(
                    onPressed: () => _send(state, 'act', action),
                    child: Text(action),
                  ),
            ],
          ),
      ],
      if (board != null) ...score,
    ];
  }
}

class _ScanScreen extends StatefulWidget {
  const _ScanScreen();

  @override
  State<_ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<_ScanScreen> {
  bool _invalid = false;
  bool _finished = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Σάρωση QR του Host')),
    body: Column(
      children: [
        Expanded(
          child: MobileScanner(
            errorBuilder: (context, error) => const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Η κάμερα δεν είναι διαθέσιμη. Επίστρεψε για χειροκίνητη σύνδεση.',
                ),
              ),
            ),
            onDetect: (capture) {
              if (!mounted || _finished) return;
              for (final barcode in capture.barcodes) {
                final parts = barcode.rawValue?.split('|');
                if (parts == null ||
                    parts.length != 3 ||
                    parts.first != 'pb1' ||
                    !RegExp(r'^[0-9a-f]{64}$').hasMatch(parts[2]))
                  continue;
                _finished = true;
                Navigator.pop(context, (parts[1], parts[2]));
                return;
              }
              if (!_invalid) setState(() => _invalid = true);
            },
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              _invalid
                  ? 'Το QR δεν είναι κωδικός Party Battle.'
                  : 'Στόχευσε το QR που δείχνει ο Host.',
            ),
          ),
        ),
      ],
    ),
  );
}
