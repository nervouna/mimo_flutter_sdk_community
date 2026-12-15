import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'gateway.dart';
import 'media.dart';
import 'welcome.dart';

class ChatApp extends StatelessWidget {
  const ChatApp({super.key, required this.createClient, required this.media});

  final http.Client Function() createClient;
  final Media media;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'MiMo Chat',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      fontFamily: 'Roboto',
      fontFamilyFallback: const ['Noto Sans SC'],
      colorScheme: ColorScheme.fromSeed(
        seedColor: indigo,
      ).copyWith(primary: indigo, onSurface: ink, onSurfaceVariant: secondary),
      scaffoldBackgroundColor: const Color(0xfff6f7ff),
      iconButtonTheme: const IconButtonThemeData(
        style: ButtonStyle(
          minimumSize: WidgetStatePropertyAll(Size.square(48)),
        ),
      ),
    ),
    home: _Chat(this),
  );
}

class _Chat extends StatefulWidget {
  const _Chat(this.app);
  final ChatApp app;

  @override
  State<_Chat> createState() => _ChatState();
}

class _ChatState extends State<_Chat> {
  final _draft = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _history = <Turn>[];
  Media get _media => widget.app.media;
  MediaFile? _image;
  Mode? _mode;
  String? _error;
  String? _progress;
  Turn? _playing;
  Timer? _timer;
  int _remaining = 0;

  Gateway? _active;
  StreamSubscription<String>? _subscription;
  String? _prompt;
  MediaFile? _sentImage;
  String _reply = '';
  String? _interruption;

  bool get _busy => _active != null;
  bool get _generating => _prompt != null && _interruption == null;
  bool get _ready => !_busy && _mode != null;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Gateway _begin(String progress) {
    final request = Gateway(widget.app.createClient());
    setState(() {
      _active = request;
      _progress = progress;
      _error = null;
    });
    return request;
  }

  // Invalidate callbacks first. A late header, transcript or player completion
  // must never update a new conversation or close its request.
  void _cancel() {
    final request = _active;
    _active = null;
    request?.close();
    _subscription?.cancel().ignore();
    _subscription = null;
    _timer?.cancel();
    _timer = null;
    if (_playing != null) _media.stopPlaying();
    _playing = null;
    _progress = null;
  }

  void _finish(Gateway request, [String? error]) {
    if (_active != request) return;
    setState(() {
      _cancel();
      _error = error;
    });
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _cancel();
    _media.dispose();
    _draft.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _reset() {
    setState(() {
      _cancel();
      _media.dispose();
      _history.clear();
      _draft.clear();
      _image = _sentImage = null;
      _prompt = _interruption = _error = null;
      _reply = '';
    });
    _refresh();
  }

  Future<void> _refresh() async {
    final request = _begin('Connecting…');
    await _check(request, refresh: true);
    _finish(request);
  }

  // Recheck before sending data, especially if the server restarted in live mode.
  Future<bool> _check(Gateway request, {bool refresh = false}) async {
    Mode? result;
    try {
      result = await request.health().timeout(const Duration(seconds: 5));
    } catch (_) {
      result = null;
    }
    if (request != _active) return false;
    final previous = _mode;
    setState(() => _mode = result);
    return result != null && (refresh || previous == result);
  }

  void _bottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  void _send({bool retry = false}) async {
    if (!_ready) return;
    if (!retry) {
      if (_draft.text.trim().isEmpty) return;
      if (_draft.text.length > messageLimit) {
        setState(() => _error = 'Shorten your message to 4,096 characters.');
        return;
      }
      _prompt = _draft.text;
      _sentImage = _image;
      _image = null;
      _draft.clear();
    }
    _reply = '';
    _interruption = null;
    final request = _begin('Waiting for a reply…');
    _bottom();
    if (!await _check(request)) {
      if (request == _active) {
        _interrupt('Check the connection mode before retrying.');
      }
      return;
    }
    if (request != _active) return;
    _subscription = request
        .chat(_history, _prompt!, _sentImage)
        .listen(
          (text) {
            if (_active != request) return;
            final follow =
                !_scroll.hasClients || _scroll.position.extentAfter < 80;
            setState(() => _reply += text);
            if (follow) _bottom();
          },
          onError: (Object _) {
            if (_active == request) _interrupt('Reply incomplete.');
          },
          onDone: () {
            if (_active != request) return;
            _history.add(Turn(_prompt!, _reply, withImage: _sentImage != null));
            if (_history.length > maxTurns) _history.removeAt(0);
            _prompt = null;
            _sentImage = null;
            _reply = '';
            _finish(request);
          },
        );
  }

  void _interrupt(String reason) {
    _interruption = reason;
    _finish(_active!);
    _bottom();
  }

  Future<void> _pick({required bool image}) async {
    final request = _begin(image ? 'Choosing image…' : 'Choosing audio…');
    try {
      final file = await _media.pick(image: image);
      if (_active != request) return;
      if (file != null && !image) {
        await _transcribe(request, file);
        return;
      }
      if (file != null) _image = file;
      _finish(request);
    } catch (_) {
      _finish(
        request,
        image
            ? 'Choose a PNG or JPEG up to 1 MiB.'
            : 'Choose a WAV or MP3 up to 5 MiB.',
      );
    }
  }

  Future<void> _record() async {
    final request = _begin('Waiting for microphone permission…');
    try {
      await _media.startRecording();
      if (_active != request) return;
      setState(() {
        _remaining = recordingSeconds;
        _timer = Timer.periodic(const Duration(seconds: 1), (_) {
          setState(() => _remaining--);
          if (_remaining == 0) _stopRecording();
        });
      });
    } catch (_) {
      _finish(
        request,
        'Recording unavailable. Check microphone permission or choose a WAV or MP3 file.',
      );
    }
  }

  void _stopRecording() {
    final request = _active!;
    _timer!.cancel();
    _timer = null;
    try {
      _transcribe(request, _media.stopRecording());
    } catch (_) {
      _finish(
        request,
        'No recording captured. Try again or choose an audio file.',
      );
    }
  }

  Future<void> _transcribe(Gateway request, MediaFile file) async {
    setState(() => _progress = 'Transcribing…');
    try {
      if (!await _check(request) || _active != request) {
        _finish(request, 'Check the connection mode and try again.');
        return;
      }
      final text = await request.transcribe(file);
      if (_active != request) return;
      _fill([if (_draft.text.isNotEmpty) _draft.text, text].join(' '));
      _finish(request);
    } catch (_) {
      _finish(
        request,
        'Transcription failed. Try recording again or choose a WAV or MP3 file.',
      );
    }
  }

  Future<void> _play(Turn turn) async {
    _playing = turn;
    final request = _begin('Preparing audio…');
    try {
      if (!await _check(request) || _active != request) {
        _finish(request, 'Check the connection mode and try again.');
        return;
      }
      final audio = await request.speech(turn.reply);
      if (_active != request) return;
      setState(
        () => _progress = _mode == Mode.live
            ? 'Playing reply…'
            : 'Playing demo chime…',
      );
      await _media.play(audio);
      _finish(request);
    } catch (_) {
      _finish(
        request,
        'Playback failed. Check browser audio permissions and try again.',
      );
    }
  }

  void _fill(String value) {
    _draft.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _focus.requestFocus();
  }

  void _newline() {
    final value = _draft.value;
    final selection = value.selection;
    if (_busy || !selection.isValid || !value.composing.isCollapsed) return;
    _draft.value = TextEditingValue(
      text: value.text.replaceRange(selection.start, selection.end, '\n'),
      selection: TextSelection.collapsed(offset: selection.start + 1),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final narrow = bounds.maxWidth < 640;
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              _header(narrow),
              Expanded(
                child: Center(
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 840),
                    padding: EdgeInsets.symmetric(horizontal: narrow ? 14 : 28),
                    child: LayoutBuilder(
                      builder: (context, space) => Column(
                        children: [
                          Expanded(
                            child: _history.isEmpty && _prompt == null
                                ? Welcome(_fill)
                                : _thread(),
                          ),
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight: space.maxHeight * .8,
                            ),
                            child: SingleChildScrollView(
                              child: _composer(narrow),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _header(bool narrow) {
    final (label, color) = switch (_mode) {
      Mode.offline => ('Offline demo', teal),
      Mode.live => ('Live · Billable', danger),
      null => (
        _progress == 'Connecting…' ? 'Connecting' : 'Disconnected',
        secondary,
      ),
    };
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: outline)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: narrow ? 12 : 32,
          vertical: narrow ? 8 : 14,
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: ink,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.graphic_eq_rounded,
                color: Color(0xff51f3d3),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              narrow ? 'MiMo' : 'MiMo Chat',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: -.6,
              ),
            ),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _busy ? null : _refresh,
                  style: TextButton.styleFrom(
                    foregroundColor: color,
                    disabledForegroundColor: color,
                    backgroundColor: color.withValues(alpha: .08),
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  icon: Icon(Icons.circle, size: 9, color: color),
                  label: Text(label, textAlign: TextAlign.center),
                ).withTip('Refresh connection'),
              ),
            ),
            SizedBox(width: narrow ? 4 : 20),
            if (narrow)
              IconButton(
                tooltip: 'New conversation',
                onPressed: _reset,
                icon: const Icon(Icons.add_comment_outlined),
              )
            else
              OutlinedButton.icon(
                onPressed: _reset,
                icon: const Icon(Icons.add_rounded),
                label: const Text('New conversation'),
              ).withTip('New conversation'),
          ],
        ),
      ),
    );
  }

  Widget _thread() => SingleChildScrollView(
    controller: _scroll,
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final turn in _history) ...[
          _user(turn.prompt, turn.withImage),
          _assistant(turn.reply, turn),
        ],
        if (_prompt != null) ...[
          _user(_prompt!, _sentImage != null),
          _assistant(_reply, null),
          if (_interruption != null)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              children: [
                Text(_interruption!, style: const TextStyle(color: danger)),
                FilledButton.tonalIcon(
                  onPressed: _ready ? () => _send(retry: true) : null,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ),
        ],
      ],
    ),
  );

  Widget _user(String text, bool image) => Align(
    alignment: Alignment.centerRight,
    child: Container(
      margin: const EdgeInsets.only(left: 44, bottom: 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: const Color(0xffe5e6ff),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            image ? 'You · Image attached' : 'You',
            style: const TextStyle(color: indigo, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(text, style: const TextStyle(fontSize: 16, height: 1.5)),
        ],
      ),
    ),
  );

  Widget _assistant(String text, Turn? turn) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.graphic_eq_rounded, color: teal),
            SizedBox(width: 6),
            Text(
              'MiMo',
              style: TextStyle(fontWeight: FontWeight.bold, color: teal),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (text.isNotEmpty)
          Text(text, style: const TextStyle(height: 1.55, fontSize: 16)),
        if (turn != null)
          if (text.length > speechLimit)
            const Text(
              'Playback supports up to 1,000 characters.',
              style: TextStyle(color: secondary),
            )
          else if (_playing != turn)
            TextButton.icon(
              icon: const Icon(Icons.volume_up_outlined, size: 20),
              onPressed: _ready ? () => _play(turn) : null,
              label: Text(
                _mode == Mode.offline ? 'Play demo chime' : 'Play reply',
              ),
            ).withTip('Play reply'),
      ],
    ),
  );

  Widget _composer(bool narrow) {
    final recording = _timer != null;
    final playing = _playing != null;
    final compact = MediaQuery.sizeOf(context).height < 560;
    final String? progress = switch ((_generating, recording)) {
      (_, true) => 'Recording · ${_remaining}s left',
      (true, _) when _reply.isNotEmpty => 'Writing…',
      _ => _progress,
    };
    return Column(
      children: [
        if (_error != null)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(_error!, style: const TextStyle(color: danger)),
            ),
          ),
        Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
          margin: const EdgeInsets.only(top: 6, bottom: 6),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: const Color(0xffbec5e3)),
            borderRadius: BorderRadius.circular(24),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0c2c2674),
                blurRadius: 18,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            children: [
              if (_image case final file?)
                Row(
                  children: [
                    const SizedBox(width: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.memory(
                        file.bytes,
                        width: 52,
                        height: 52,
                        fit: BoxFit.cover,
                        cacheWidth: 120,
                        semanticLabel: 'Selected image',
                        errorBuilder: (_, _, _) =>
                            const Icon(Icons.broken_image_outlined),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '${file.type == 'image/png' ? 'PNG' : 'JPEG'} · ${(file.bytes.length / 1024).ceil()} KiB',
                      ),
                    ),
                    IconButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() => _image = null),
                      tooltip: 'Remove image',
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.enter): () {
                    if (_draft.value.composing.isCollapsed) _send();
                  },
                  const SingleActivator(LogicalKeyboardKey.enter, shift: true):
                      _newline,
                },
                child: TextField(
                  controller: _draft,
                  focusNode: _focus,
                  readOnly: _busy,
                  minLines: 1,
                  maxLines: compact ? 2 : 5,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  decoration: InputDecoration(
                    hintText: _image == null
                        ? 'Message MiMo…'
                        : 'Ask about this image…',
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 12,
                    ),
                  ),
                ),
              ),
              if (progress != null)
                Row(
                  children: [
                    const SizedBox(width: 10),
                    if (recording)
                      const Icon(Icons.mic_rounded, color: danger)
                    else
                      const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          progress,
                          style: TextStyle(
                            color: recording ? danger : secondary,
                          ),
                        ),
                      ),
                    ),
                    if (recording || _generating || playing)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: danger),
                        onPressed: recording
                            ? _stopRecording
                            : playing
                            ? () => _finish(_active!)
                            : () => _interrupt('Stopped.'),
                        icon: const Icon(Icons.stop_rounded),
                        label: const Text('Stop'),
                      ).withTip(
                        recording
                            ? 'Stop recording'
                            : playing
                            ? 'Stop playback'
                            : 'Stop generation',
                      ),
                  ],
                )
              else
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Attach image',
                      icon: const Icon(Icons.image_outlined),
                      onPressed: () => _pick(image: true),
                    ),
                    IconButton(
                      tooltip: 'Transcribe audio file',
                      icon: const Icon(Icons.audio_file_outlined),
                      onPressed: _ready ? () => _pick(image: false) : null,
                    ),
                    IconButton(
                      tooltip: 'Record voice',
                      icon: const Icon(Icons.mic_none_rounded),
                      onPressed: _ready ? _record : null,
                    ),
                    if (narrow)
                      const Spacer()
                    else
                      const Expanded(
                        child: Text(
                          'Shift + Enter for a new line',
                          textAlign: TextAlign.end,
                          style: TextStyle(fontSize: 12, color: secondary),
                        ),
                      ),
                    const SizedBox(width: 10),
                    ValueListenableBuilder(
                      valueListenable: _draft,
                      builder: (context, value, _) => IconButton.filled(
                        style: IconButton.styleFrom(
                          disabledBackgroundColor: const Color(0xffe4e6f8),
                          disabledForegroundColor: secondary,
                        ),
                        tooltip: 'Send message',
                        onPressed: _ready && value.text.trim().isNotEmpty
                            ? _send
                            : null,
                        icon: const Icon(Icons.arrow_upward_rounded),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(4, 4, 4, compact ? 4 : 18),
          child: Text(
            switch (_mode) {
              Mode.offline =>
                'Local demo · Sample replies, transcripts and audio',
              Mode.live =>
                'Live · Text, images and audio go to MiMo. Charges may apply.',
              null =>
                _busy
                    ? 'Checking the local server…'
                    : 'Start the local server on port 8787, then refresh the connection.',
            },
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: secondary),
          ),
        ),
      ],
    );
  }
}

extension on Widget {
  Widget withTip(String message) => Tooltip(message: message, child: this);
}
