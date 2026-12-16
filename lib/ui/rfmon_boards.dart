import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../rfmon/rfmon_api.dart';
import 'chassis.dart';

class FoundEsp {
  FoundEsp({required this.name, required this.bleId, required this.rssi});

  final String name;
  final String bleId;
  final int rssi;

  String get stationMac => RfmonApi.stationMacFromBle(bleId);
  bool get nameOk => RfmonApi.nameMatchesStation(name, stationMac);
}

class RfmonBoards extends StatelessWidget {
  const RfmonBoards({super.key});

  @override
  Widget build(BuildContext context) {
    return const Navigator(
      onGenerateRoute: _hubRoute,
    );
  }
}

void _open(BuildContext context, Widget page) {
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(builder: (_) => page),
  );
}

MaterialPageRoute<void> _hubRoute(RouteSettings settings) {
  return MaterialPageRoute<void>(builder: (_) => const RfmonHub());
}

class RfmonHub extends StatelessWidget {
  const RfmonHub({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        const Text(
          'The account on rfmon.tmdrake.com. Search finds a nearby ESP32. Monitors are the boards already attached.',
          style: TextStyle(color: Chassis.muted),
        ),
        const SizedBox(height: 16),
        _HubTile(
          title: 'Profile',
          subtitle: 'Name, callsign, email',
          onTap: () => _open(context, const ProfileScreen()),
        ),
        _HubTile(
          title: 'Monitors',
          subtitle: 'Boards on this account',
          onTap: () => _open(context, const MonitorsScreen()),
        ),
        _HubTile(
          title: 'Search',
          subtitle: 'Find an ESP32 named rfmon-',
          onTap: () => _open(context, const SearchScreen()),
        ),
      ],
    );
  }
}

class _HubTile extends StatelessWidget {
  const _HubTile({required this.title, required this.subtitle, required this.onTap});

  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Chassis.panel,
      child: ListTile(
        title: Text(title, style: Chassis.mono.copyWith(color: Chassis.ink, fontSize: 16)),
        subtitle: Text(subtitle, style: const TextStyle(color: Chassis.muted)),
        trailing: const Icon(Icons.chevron_right, color: Chassis.muted),
        onTap: onTap,
      ),
    );
  }
}

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final Map<String, FoundEsp> _found = {};
  bool _scanning = false;
  String _status = 'Search for a board named rfmon-.';

  Future<bool> _permissions() async {
    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();
    final scan = statuses[Permission.bluetoothScan]?.isGranted ?? true;
    final conn = statuses[Permission.bluetoothConnect]?.isGranted ?? true;
    return scan && conn;
  }

  Future<void> _scan() async {
    if (_scanning) return;
    final ok = await _permissions();
    if (!ok) {
      setState(() => _status = 'Bluetooth permission is required to search.');
      return;
    }
    setState(() {
      _scanning = true;
      _found.clear();
      _status = 'Searching...';
    });
    StreamSubscription<List<ScanResult>>? sub;
    try {
      sub = FlutterBluePlus.scanResults.listen((results) {
        var changed = false;
        for (final result in results) {
          final name = result.advertisementData.advName;
          if (!name.toLowerCase().startsWith('rfmon-')) continue;
          _found[result.device.remoteId.str] = FoundEsp(
            name: name,
            bleId: result.device.remoteId.str,
            rssi: result.rssi,
          );
          changed = true;
        }
        if (changed && mounted) setState(() {});
      });
      await FlutterBluePlus.startScan(
        timeout: const Duration(seconds: 8),
        androidUsesFineLocation: false,
      );
      await Future<void>.delayed(const Duration(seconds: 8));
    } catch (e) {
      if (mounted) setState(() => _status = 'Scan failed.');
    } finally {
      await FlutterBluePlus.stopScan();
      await sub?.cancel();
      if (mounted) {
        setState(() {
          _scanning = false;
          _status = _found.isEmpty
              ? 'No rfmon- board heard. Put the board in setup and search again.'
              : '${_found.length} board${_found.length == 1 ? '' : 's'} nearby.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final found = _found.values.toList()
      ..sort((a, b) => b.rssi.compareTo(a.rssi));
    return Scaffold(
      backgroundColor: Chassis.bg,
      appBar: AppBar(title: const Text('Search', style: Chassis.mono)),
      body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Text(_status, style: const TextStyle(color: Chassis.muted)),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _scanning ? null : _scan,
          child: Text(_scanning ? 'Searching...' : 'Search for ESP32'),
        ),
        const SizedBox(height: 16),
        const Text('NEARBY', style: Chassis.mono),
        const SizedBox(height: 8),
        if (found.isEmpty)
          const Text('None yet.', style: TextStyle(color: Chassis.muted))
        else
          for (final board in found)
            Card(
              color: Chassis.panel,
              child: ListTile(
                title: Text(board.name, style: Chassis.mono.copyWith(color: Chassis.green)),
                subtitle: Text(
                  board.stationMac.isEmpty
                      ? board.bleId
                      : RfmonApi.formatMac(board.stationMac),
                  style: const TextStyle(color: Chassis.muted),
                ),
                trailing: Text('${board.rssi}', style: const TextStyle(color: Chassis.muted)),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => BoardScreen(board: board)),
                  );
                },
              ),
            ),
      ],
      ),
    );
  }
}

class BoardScreen extends StatefulWidget {
  const BoardScreen({super.key, required this.board});

  final FoundEsp board;

  @override
  State<BoardScreen> createState() => _BoardScreenState();
}

class _BoardScreenState extends State<BoardScreen> {
  late final TextEditingController _mac;
  late final TextEditingController _label;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final station = widget.board.stationMac;
    _mac = TextEditingController(text: station.isEmpty ? '' : RfmonApi.formatMac(station));
    _label = TextEditingController(text: 'bench');
  }

  @override
  void dispose() {
    _mac.dispose();
    _label.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      var session = await RfmonApi.saved();
      if (session == null) {
        if (!mounted) return;
        final ok = await Navigator.push<bool>(
          context,
          MaterialPageRoute(builder: (_) => const SignInScreen()),
        );
        if (ok != true) return;
        session = await RfmonApi.saved();
      }
      if (session == null) return;
      await RfmonApi.claim(session, _mac.text, _label.text);
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => AddedScreen(mac: RfmonApi.formatMac(_mac.text)),
        ),
      );
    } on RfmonApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Chassis.bg,
      appBar: AppBar(title: Text(widget.board.name, style: Chassis.mono.copyWith(color: Chassis.green))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'This is the station MAC to attach. It is the address on the serial TUI. Confirm it before adding.',
            style: TextStyle(color: Chassis.muted),
          ),
          const SizedBox(height: 12),
          if (!widget.board.nameOk)
            const Text(
              'The Bluetooth name does not match the MAC derived from the radio address. Check the TUI.',
              style: TextStyle(color: Chassis.amber),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _mac,
            style: Chassis.mono.copyWith(color: Chassis.ink, fontSize: 16),
            decoration: const InputDecoration(labelText: 'Station MAC'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _label,
            decoration: const InputDecoration(labelText: 'Label'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Chassis.danger)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _add,
            child: Text(_busy ? 'Adding...' : 'Add to account'),
          ),
        ],
      ),
    );
  }
}

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await RfmonApi.signIn(_email.text, _password.text);
      if (!mounted) return;
      Navigator.pop(context, true);
    } on RfmonApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Chassis.bg,
      appBar: AppBar(title: const Text('RFMON account', style: Chassis.mono)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Sign in with the customer account. The site secret stays on the board.',
            style: TextStyle(color: Chassis.muted),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Email'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Password'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Chassis.danger)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? 'Signing in...' : 'Sign in'),
          ),
        ],
      ),
    );
  }
}

class AddedScreen extends StatelessWidget {
  const AddedScreen({super.key, required this.mac});

  final String mac;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Chassis.bg,
      appBar: AppBar(title: const Text('Added', style: Chassis.mono)),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(mac, style: Chassis.mono.copyWith(color: Chassis.green, fontSize: 18)),
            const SizedBox(height: 12),
            const Text(
              'This MAC is on the account. The board still needs WiFi and the site secret before it checks in. Use the serial TUI for that.',
              style: TextStyle(color: Chassis.muted),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}

class MonitorsScreen extends StatefulWidget {
  const MonitorsScreen({super.key});

  @override
  State<MonitorsScreen> createState() => _MonitorsScreenState();
}

class _MonitorsScreenState extends State<MonitorsScreen> {
  List<RfmonBoard> _boards = [];
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<RfmonSession?> _session() async {
    final session = await RfmonApi.saved();
    if (session != null) return session;
    if (!mounted) return null;
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const SignInScreen()),
    );
    if (ok != true) return null;
    return RfmonApi.saved();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final session = await _session();
      if (session == null) {
        if (mounted) Navigator.pop(context);
        return;
      }
      final list = await RfmonApi.monitors(session);
      if (!mounted) return;
      setState(() => _boards = list);
    } on RfmonApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Chassis.bg,
      appBar: AppBar(
        title: const Text('Monitors', style: Chassis.mono),
        actions: [
          IconButton(onPressed: _busy ? null : _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: _busy
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_error != null)
                  Text(_error!, style: const TextStyle(color: Chassis.danger)),
                if (_boards.isEmpty)
                  const Text('No boards on this account yet. Search to add one.', style: TextStyle(color: Chassis.muted))
                else
                  for (final board in _boards)
                    Card(
                      color: Chassis.panel,
                      child: ListTile(
                        title: Text(board.label.isEmpty ? 'Monitor' : board.label),
                        subtitle: Text(_monitorLine(board), style: const TextStyle(color: Chassis.muted)),
                        trailing: const Icon(Icons.chevron_right, color: Chassis.muted),
                        onTap: () async {
                          final changed = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(builder: (_) => MaintainScreen(board: board)),
                          );
                          if (changed == true) await _load();
                        },
                      ),
                    ),
              ],
            ),
    );
  }
}

String _monitorLine(RfmonBoard board) {
  final bits = <String>[board.mac];
  final rf = board.readings('rf-power');
  final temp = board.readings('temp');
  final ptt = board.readings('ptt');
  if (rf != null && rf['percent'] != null) bits.add('RF ${rf['percent']}%');
  if (temp != null) {
    final channels = temp['channels'];
    if (channels is List && channels.isNotEmpty && channels.first is Map) {
      final c = (channels.first as Map)['c'];
      if (c != null) bits.add('$c C');
    }
  }
  if (ptt != null && ptt['keyed'] == true) bits.add('keyed');
  return bits.join('  ');
}

class MaintainScreen extends StatefulWidget {
  const MaintainScreen({super.key, required this.board});

  final RfmonBoard board;

  @override
  State<MaintainScreen> createState() => _MaintainScreenState();
}

class _MaintainScreenState extends State<MaintainScreen> {
  late final TextEditingController _label;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _label = TextEditingController(text: widget.board.label);
  }

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final session = await RfmonApi.saved();
      if (session == null) throw RfmonApiException('Sign in again.');
      await RfmonApi.claim(session, widget.board.mac, _label.text);
      if (!mounted) return;
      Navigator.pop(context, true);
    } on RfmonApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _release() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Chassis.panel,
        title: const Text('Release this board?'),
        content: const Text('It leaves this account. The board itself is not erased. Use the serial TUI to factory reset it.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Release')),
        ],
      ),
    );
    if (yes != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final session = await RfmonApi.saved();
      if (session == null) throw RfmonApiException('Sign in again.');
      await RfmonApi.release(session, widget.board.mac);
      if (!mounted) return;
      Navigator.pop(context, true);
    } on RfmonApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final board = widget.board;
    return Scaffold(
      backgroundColor: Chassis.bg,
      appBar: AppBar(title: const Text('Maintain', style: Chassis.mono)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(board.mac, style: Chassis.mono.copyWith(color: Chassis.green, fontSize: 16)),
          const SizedBox(height: 8),
          Text(_seen(board), style: const TextStyle(color: Chassis.muted)),
          const SizedBox(height: 16),
          TextField(
            controller: _label,
            decoration: const InputDecoration(labelText: 'Label'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Chassis.danger)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(_busy ? 'Saving...' : 'Save label'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _busy ? null : _release,
            child: const Text('Release from account'),
          ),
        ],
      ),
    );
  }
}

String _seen(RfmonBoard board) {
  final at = board.receivedAt('temp') ?? board.receivedAt('rf-power') ?? board.receivedAt('ptt');
  if (at == null) return 'No check-in stored yet.';
  return 'Last check-in $at';
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _name = TextEditingController();
  final _call = TextEditingController();
  final _email = TextEditingController();
  final _current = TextEditingController();
  final _next = TextEditingController();
  String _plan = '';
  bool _busy = true;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _call.dispose();
    _email.dispose();
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      var session = await RfmonApi.saved();
      if (session == null) {
        if (!mounted) return;
        final ok = await Navigator.push<bool>(
          context,
          MaterialPageRoute(builder: (_) => const SignInScreen()),
        );
        if (ok != true) {
          if (mounted) Navigator.pop(context);
          return;
        }
        session = await RfmonApi.saved();
      }
      if (session == null) return;
      final profile = await RfmonApi.profile(session);
      if (!mounted) return;
      _name.text = profile.name;
      _call.text = profile.callsign;
      _email.text = profile.email;
      setState(() => _plan = profile.plan);
    } on RfmonApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final session = await RfmonApi.saved();
      if (session == null) throw RfmonApiException('Sign in again.');
      await RfmonApi.saveProfile(
        session,
        name: _name.text,
        callsign: _call.text,
        email: _email.text,
        currentPassword: _current.text,
        newPassword: _next.text,
      );
      if (!mounted) return;
      Navigator.pop(context);
    } on RfmonApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    await RfmonApi.forget();
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Chassis.bg,
      appBar: AppBar(title: const Text('Profile', style: Chassis.mono)),
      body: _busy
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  _plan == 'station' ? 'Station plan' : 'No station plan',
                  style: const TextStyle(color: Chassis.muted),
                ),
                const SizedBox(height: 12),
                TextField(controller: _name, decoration: const InputDecoration(labelText: 'Name')),
                const SizedBox(height: 12),
                TextField(
                  controller: _call,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Callsign'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _current,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Current password'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _next,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'New password'),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Current password is required to change the email or the password.',
                  style: TextStyle(color: Chassis.muted),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: Chassis.danger)),
                ],
                const SizedBox(height: 16),
                FilledButton(onPressed: _save, child: const Text('Save profile')),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: _signOut, child: const Text('Sign out')),
              ],
            ),
    );
  }
}
