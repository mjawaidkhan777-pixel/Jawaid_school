import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../app.dart';
import '../core/help.dart';
import '../widgets/common.dart';
import '../l10n/l10n.dart';

/// Opens the help centre, or one guide straight away when [focus] names it.
Future<void> openHelp(BuildContext context, {String? focus}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => HelpScreen(focus: focus)));

/// A "?" button for app bars: opens the guide for the screen it sits on.
class HelpButton extends StatelessWidget {
  const HelpButton(this.guide, {super.key});
  final String guide;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tr('Help'),
    icon: const Icon(Icons.help_outline),
    onPressed: () => openHelp(context, focus: guide),
  );
}

IconData _topicIcon(String topic) => switch (topic) {
  'Classes' => Icons.groups_outlined,
  'Exams' => Icons.edit_note,
  'Messages' => Icons.forum_outlined,
  'Scanning' => Icons.qr_code_scanner,
  'Canteen' => Icons.point_of_sale,
  _ => Icons.lightbulb_outline,
};

/// Short guides for teachers, the gate and the canteen. The list shows only what this person uses.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key, this.focus});
  final String? focus;

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  Future<List<HelpGuide>>? _data;
  String _q = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _data ??= Help(AppScope.of(context).session.api).guides();
  }

  void _retry() => setState(() => _data = Help(AppScope.of(context).session.api).guides());

  @override
  Widget build(BuildContext context) {
    final user = AppScope.of(context).session.user;
    return FutureBuilder<List<HelpGuide>>(
      future: _data,
      builder: (context, snap) {
        Widget body;
        String title = widget.focus == null ? tr('Help & guides') : tr('Help');
        if (snap.hasError) {
          body = Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.wifi_off, size: 40, color: Colors.black38),
                  const SizedBox(height: 10),
                  Text(errorText(snap.error!), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton.tonal(onPressed: _retry, child: Text(tr('Try again'))),
                ],
              ),
            ),
          );
        } else if (!snap.hasData) {
          body = const Center(child: CircularProgressIndicator());
        } else {
          // Only the guides for what this person does in the app.
          final mine = snap.data!.where((g) {
            if (user == null) return true;
            return switch (g.audience) {
              'teacher' => user.canTeach,
              'gate' => user.canScanAttendance,
              'canteen' => user.canSell,
              _ => false,
            };
          }).toList();
          final focus = widget.focus == null ? null : mine.where((g) => g.key == widget.focus).firstOrNull;
          if (focus != null) {
            title = focus.topic;
            body = GuideBody(guide: focus, fromScreen: true);
          } else {
            body = _list(mine);
          }
        }
        return Scaffold(
          appBar: AppBar(title: Text(title)),
          body: body,
        );
      },
    );
  }

  Widget _list(List<HelpGuide> guides) {
    final q = _q.trim().toLowerCase();
    final found = q.isEmpty
        ? guides
        : guides
              .where(
                (g) =>
                    g.title.toLowerCase().contains(q) ||
                    (g.summary ?? '').toLowerCase().contains(q) ||
                    g.steps.any((s) => s.toLowerCase().contains(q)),
              )
              .toList();
    final topics = <String, List<HelpGuide>>{};
    for (final g in found) {
      topics.putIfAbsent(g.topic, () => []).add(g);
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          onChanged: (v) => setState(() => _q = v),
          decoration: InputDecoration(
            hintText: tr('Search, e.g. register'),
            prefixIcon: Icon(Icons.search),
            border: OutlineInputBorder(),
          ),
        ),
        if (found.isEmpty)
          Padding(
            padding: EdgeInsets.all(32),
            child: Text(tr('No guide matches. Try another word, or ask the school office.'), textAlign: TextAlign.center),
          ),
        for (final t in topics.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
            child: Text(t.key, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          ),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (i, g) in t.value.indexed) ...[
                  if (i > 0) const Divider(height: 1, indent: 72),
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: accent.withValues(alpha: 0.12),
                      child: Icon(_topicIcon(g.topicKey), color: accent),
                    ),
                    title: Text(g.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: g.summary == null ? null : Text(g.summary!),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (g.videoUrl != null)
                          Icon(Icons.play_circle_outline, color: accent, semanticLabel: tr('Has a video')),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => Scaffold(
                          appBar: AppBar(title: Text(g.topic)),
                          body: GuideBody(guide: g),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// One guide: the video, the numbered steps, and "Was this helpful?".
class GuideBody extends StatelessWidget {
  const GuideBody({super.key, required this.guide, this.fromScreen = false});
  final HelpGuide guide;
  final bool fromScreen;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(guide.title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        if (guide.summary != null) ...[
          const SizedBox(height: 4),
          Text(guide.summary!, style: const TextStyle(color: Colors.black54, fontSize: 15)),
        ],
        if (guide.videoUrl != null) ...[
          const SizedBox(height: 16),
          guide.playsHere ? HelpVideo(url: guide.videoUrl!) : _VideoLink(url: guide.videoUrl!),
        ],
        const SizedBox(height: 16),
        for (final (i, s) in guide.steps.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: accent,
                  child: Text(
                    '${i + 1}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(s, style: const TextStyle(fontSize: 16, height: 1.35)),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        _Helpful(guide: guide),
        if (fromScreen)
          Center(
            child: TextButton.icon(
              onPressed: () =>
                  Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => const HelpScreen())),
              icon: const Icon(Icons.menu_book_outlined),
              label: Text(tr('See all help guides')),
            ),
          ),
      ],
    );
  }
}

class _Helpful extends StatefulWidget {
  const _Helpful({required this.guide});
  final HelpGuide guide;

  @override
  State<_Helpful> createState() => _HelpfulState();
}

class _HelpfulState extends State<_Helpful> {
  late bool? _answer = widget.guide.myAnswer;

  Future<void> _say(bool helpful) async {
    final before = _answer;
    setState(() => _answer = helpful);
    try {
      await Help(AppScope.of(context).session.api).feedback(widget.guide.key, helpful: helpful);
    } catch (e) {
      if (!mounted) return;
      setState(() => _answer = before);
      showSnack(context, errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = _answer;
    Widget answer(String label, IconData icon, bool value) => a == value
        ? FilledButton.icon(onPressed: () => _say(value), icon: Icon(icon, size: 18), label: Text(label))
        : OutlinedButton.icon(onPressed: () => _say(value), icon: Icon(icon, size: 18), label: Text(label));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              a == null
                  ? tr('Was this helpful?')
                  : (a
                        ? tr('Thank you! Glad it helped.')
                        : tr('Sorry. Ask the school office, and we will improve this guide.')),
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                answer(tr('Yes'), Icons.thumb_up_alt_outlined, true),
                const SizedBox(width: 12),
                answer(tr('No'), Icons.thumb_down_alt_outlined, false),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VideoLink extends StatelessWidget {
  const _VideoLink({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) => Card(
    color: accent,
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: const Icon(Icons.play_circle_fill, color: Colors.white, size: 40),
      title: Text(
        tr('Watch the video'),
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
      ),
      subtitle: Text(tr('Opens in your video app'), style: TextStyle(color: Colors.white70)),
      trailing: const Icon(Icons.open_in_new, color: Colors.white),
      onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
    ),
  );
}

/// The app's own short recordings, played here. Nothing downloads until it is tapped.
class HelpVideo extends StatefulWidget {
  const HelpVideo({super.key, required this.url});
  final String url;

  @override
  State<HelpVideo> createState() => _HelpVideoState();
}

class _HelpVideoState extends State<HelpVideo> {
  VideoPlayerController? _c;
  bool _failed = false;

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final c = VideoPlayerController.networkUrl(Uri.parse(Help(AppScope.of(context).session.api).mediaUrl(widget.url)));
    setState(() {
      _c = c;
      _failed = false;
    });
    try {
      await c.initialize();
      await c.setVolume(0);
      await c.play();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null || _failed) {
      return Semantics(
        button: true,
        label: tr('Play the video'),
        excludeSemantics: true,
        child: Card(
          color: accent,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _start,
            child: SizedBox(
              height: 170,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircleAvatar(
                      radius: 34,
                      backgroundColor: Colors.white,
                      child: Icon(Icons.play_arrow, color: accent, size: 44),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _failed ? tr('Could not play the video. Tap to try again.') : tr('Watch the video'),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Card(
      color: const Color(0xFF111827),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: 520,
        child: !c.value.isInitialized
            ? const Center(child: CircularProgressIndicator(color: Colors.white))
            : VideoStage(
                controller: c,
                onFullScreen: () async {
                  // Full screen gets a player of its own: one video can't be shown in two places.
                  final wasPlaying = c.value.isPlaying;
                  await c.pause();
                  if (!context.mounted) return;
                  final at = await Navigator.of(context).push<(Duration, bool)>(
                    MaterialPageRoute<(Duration, bool)>(
                      fullscreenDialog: true,
                      builder: (_) => _FullScreenVideo(url: c.dataSource, start: c.value.position, play: wasPlaying),
                    ),
                  );
                  if (at == null) return;
                  await c.seekTo(at.$1);
                  if (at.$2) await c.play();
                },
              ),
      ),
    );
  }
}

/// The playing video: tap to pause or play again, drag the bar to jump.
class VideoStage extends StatelessWidget {
  const VideoStage({super.key, required this.controller, this.onFullScreen});
  final VideoPlayerController controller;
  final VoidCallback? onFullScreen;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: c,
      builder: (context, v, _) {
        final ended = v.position >= v.duration && !v.isPlaying;
        return Stack(
          alignment: Alignment.center,
          children: [
            Center(
              child: AspectRatio(aspectRatio: v.aspectRatio, child: VideoPlayer(c)),
            ),
            Positioned.fill(
              child: Semantics(
                button: true,
                label: v.isPlaying ? tr('Pause') : tr('Play'),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (ended) {
                      c.seekTo(Duration.zero).then((_) => c.play());
                    } else {
                      v.isPlaying ? c.pause() : c.play();
                    }
                  },
                ),
              ),
            ),
            if (!v.isPlaying)
              IgnorePointer(
                child: CircleAvatar(
                  radius: 32,
                  backgroundColor: Colors.black54,
                  child: Icon(ended ? Icons.replay : Icons.play_arrow, color: Colors.white, size: 38),
                ),
              ),
            if (onFullScreen != null)
              PositionedDirectional(
                top: 6,
                end: 6,
                child: IconButton(
                  tooltip: tr('Full screen'),
                  style: IconButton.styleFrom(backgroundColor: Colors.black45),
                  icon: const Icon(Icons.fullscreen, color: Colors.white),
                  onPressed: onFullScreen,
                ),),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: VideoProgressIndicator(
                c,
                allowScrubbing: true,
                padding: const EdgeInsets.only(top: 10),
                colors: const VideoProgressColors(playedColor: accent, bufferedColor: Colors.white24),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _FullScreenVideo extends StatefulWidget {
  const _FullScreenVideo({required this.url, required this.start, required this.play});
  final String url;
  final Duration start;
  final bool play;

  @override
  State<_FullScreenVideo> createState() => _FullScreenVideoState();
}

class _FullScreenVideoState extends State<_FullScreenVideo> {
  late final VideoPlayerController _c = VideoPlayerController.networkUrl(Uri.parse(widget.url));

  @override
  void initState() {
    super.initState();
    _c
        .initialize()
        .then((_) async {
          await _c.setVolume(0);
          await _c.seekTo(widget.start);
          if (widget.play) await _c.play();
          if (mounted) setState(() {});
        })
        .catchError((Object _) {});
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop((_c.value.position, _c.value.isPlaying));

  @override
  Widget build(BuildContext context) => PopScope(
    // The phone's back button also takes the place in the video back with it.
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _close();
    },
    child: Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        leading: IconButton(tooltip: tr('Close'), icon: const Icon(Icons.close), onPressed: _close),
      ),
      body: SafeArea(
        child: _c.value.isInitialized
            ? VideoStage(controller: _c)
            : const Center(child: CircularProgressIndicator(color: Colors.white)),
      ),
    ),
  );
}
