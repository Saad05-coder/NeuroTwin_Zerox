import 'dart:async';
import 'dart:js_interop';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

class TwinView extends StatefulWidget {
  const TwinView({super.key, required this.uri, required this.payload});

  final Uri uri;
  final String payload;

  @override
  State<TwinView> createState() => _TwinViewState();
}

class _TwinViewState extends State<TwinView> {
  web.HTMLIFrameElement? _frame;
  late final JSFunction _listener;
  late final JSFunction _loadListener;
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    _listener = ((web.Event event) {
      final message = event as web.MessageEvent;
      final data = message.data;
      if (data.isA<JSString>() &&
          message.origin == widget.uri.origin &&
          message.source == _frame?.contentWindow &&
          (data as JSString).toDart == 'neurotwin-viewer-ready') {
        _send();
      }
    }).toJS;
    _loadListener = ((web.Event event) {
      _sendWithRetry();
    }).toJS;
    web.window.addEventListener('message', _listener);
  }

  @override
  void didUpdateWidget(covariant TwinView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uri != widget.uri || oldWidget.payload != widget.payload) {
      _sendWithRetry();
    }
  }

  void _send() {
    if (!mounted) return;
    _frame?.contentWindow?.postMessage(
      widget.payload.toJS,
      widget.uri.origin.toJS,
    );
  }

  void _sendWithRetry() {
    _retry?.cancel();
    _send();
    // A bounded retry covers iframe creation and missed ready messages.
    // The viewer ignores identical payloads so playback is not reset.
    _retry = Timer.periodic(const Duration(milliseconds: 500), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      _send();
      if (timer.tick >= 16) timer.cancel();
    });
  }

  @override
  void dispose() {
    _retry?.cancel();
    _frame?.removeEventListener('load', _loadListener);
    web.window.removeEventListener('message', _listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView.fromTagName(
      tagName: 'iframe',
      onElementCreated: (Object element) {
        if (!mounted) return;
        final frame = element as web.HTMLIFrameElement;
        _frame?.removeEventListener('load', _loadListener);
        _frame = frame;
        frame.title = 'NeuroTwin • عارض الحركة';
        frame.setAttribute('referrerpolicy', 'strict-origin-when-cross-origin');
        frame.setAttribute('sandbox', 'allow-scripts allow-same-origin');
        frame.setAttribute('allow', 'camera');
        frame.style.width = '100%';
        frame.style.height = '100%';
        frame.style.border = '0';
        frame.style.backgroundColor = '#101d2b';
        frame.addEventListener('load', _loadListener);
        frame.src = widget.uri.replace(queryParameters: {
          ...widget.uri.queryParameters,
          'parent_origin': web.window.location.origin,
        }).toString();
        _sendWithRetry();
      },
    );
  }
}
