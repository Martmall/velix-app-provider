import 'dart:async';

import 'package:flutter/widgets.dart';

/// Rebuilds every second with the time left until [until] (null when there's no deadline), and
/// calls [onDone] once when it reaches zero so the screen can fetch the server's new state.
/// (Same as the customer app's booking page countdown.)
class Countdown extends StatefulWidget {
  final DateTime? until;
  final VoidCallback onDone;
  final Widget Function(Duration? left) builder;
  const Countdown({super.key, required this.until, required this.onDone, required this.builder});

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? _timer;
  bool _fired = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void didUpdateWidget(Countdown old) {
    super.didUpdateWidget(old);
    if (old.until != widget.until) _fired = false;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final until = widget.until;
    if (until == null) return widget.builder(null);
    var left = until.difference(DateTime.now());
    if (left.isNegative) left = Duration.zero;
    if (left == Duration.zero && !_fired) {
      _fired = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.onDone());
    }
    return widget.builder(left);
  }
}

/// "1h 52m", "14 min", "less than a minute".
String formatDuration(Duration d) {
  if (d.inHours >= 1) return '${d.inHours}h ${d.inMinutes.remainder(60)}m';
  if (d.inMinutes >= 1) return '${d.inMinutes} min';
  return 'less than a minute';
}
