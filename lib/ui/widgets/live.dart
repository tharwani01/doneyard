import 'package:material_ui/material_ui.dart';

/// Rebuilds from a stream, and opens a new stream when [keys] change.
///
/// While a new stream loads, the last value stays on screen, so changing the
/// day or the month does not flash.
class Live<T> extends StatefulWidget {
  const Live({
    required this.open,
    required this.builder,
    this.keys = const [],
    super.key,
  });

  final Stream<T> Function() open;
  final List<Object?> keys;
  final Widget Function(BuildContext context, T value) builder;

  @override
  State<Live<T>> createState() => _LiveState<T>();
}

class _LiveState<T> extends State<Live<T>> {
  late Stream<T> _stream = widget.open();

  @override
  void didUpdateWidget(Live<T> old) {
    super.didUpdateWidget(old);
    for (var i = 0; i < widget.keys.length; i++) {
      if (widget.keys[i] != old.keys[i]) {
        _stream = widget.open();
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<T>(
    stream: _stream,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        Error.throwWithStackTrace(snapshot.error!, snapshot.stackTrace!);
      }
      // Null can be a real value here, meaning "deleted", so having no value
      // yet is told apart by the connection.
      if (!snapshot.hasData &&
          snapshot.connectionState != ConnectionState.active) {
        return const SizedBox.shrink();
      }
      return widget.builder(context, snapshot.data as T);
    },
  );
}
