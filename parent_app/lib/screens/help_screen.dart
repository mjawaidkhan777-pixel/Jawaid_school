import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../api/models.dart';
import '../app.dart';
import '../ui/kit.dart';
import '../ui/tokens.dart';
import '../widgets/common.dart';
import '../l10n/l10n.dart';

/// Opens the help centre, or one guide straight away when [focus] names it.
Future<void> openHelp(BuildContext context, {String? focus}) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => HelpScreen(focus: focus)));

/// A small "?" button for app bars: opens the guide for the screen it sits on.
class HelpButton extends StatelessWidget {
  const HelpButton(this.guide, {super.key});
  final String guide;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tr('Help'),
    icon: const Icon(Icons.help_outline_rounded),
    onPressed: () => openHelp(context, focus: guide),
  );
}

IconData topicIcon(String topic) => switch (topic) {
  'Getting started' => Icons.rocket_launch_rounded,
  'Fees' => Icons.payments_rounded,
  'Messages' => Icons.chat_bubble_rounded,
  'Your child' => Icons.child_care_rounded,
  'Canteen' => Icons.restaurant_rounded,
  _ => Icons.lightbulb_rounded,
};

Color topicColor(String topic) => switch (topic) {
  'Getting started' => const Color(0xFF6366F1),
  'Fees' => AppColors.success,
  'Messages' => AppColors.info,
  'Your child' => const Color(0xFFEC4899),
  'Canteen' => const Color(0xFFF59E0B),
  _ => const Color(0xFF8B5CF6),
};

/// Help centre: short guides, most with a video, grouped by topic and searchable.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key, this.focus});

  /// Show this guide on its own (from a screen's "?" button).
  final String? focus;

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  final _search = TextEditingController();
  String _q = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(HelpGuide g) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => GuideScreen(guide: g)));

  @override
  Widget build(BuildContext context) {
    final repo = AppScope.of(context).repo;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.focus == null ? tr('Help & guides') : tr('Help')),
      ),
      body: AsyncView<List<HelpGuide>>(
        load: repo.helpGuides,
        builder: (context, guides, reload) {
          final focus = widget.focus == null
              ? null
              : guides.where((g) => g.key == widget.focus).firstOrNull;
          if (focus != null) return GuideBody(guide: focus, fromScreen: true);
          return _list(context, guides);
        },
      ),
    );
  }

  Widget _list(BuildContext context, List<HelpGuide> guides) {
    final brand = Theme.of(context).colorScheme.primary;
    final q = _q.trim().toLowerCase();
    final found = q.isEmpty
        ? guides
        : guides
              .where(
                (g) =>
                    g.title.toLowerCase().contains(q) ||
                    (g.summary ?? '').toLowerCase().contains(q) ||
                    g.topic.toLowerCase().contains(q) ||
                    g.steps.any((s) => s.toLowerCase().contains(q)),
              )
              .toList();
    final videos = guides.where((g) => g.videoUrl != null).toList();
    final topics = <String, List<HelpGuide>>{};
    for (final g in found) {
      topics.putIfAbsent(g.topic, () => []).add(g);
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, 40),
      children: [
        Surface(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [shade(brand, 0.04), shade(brand, -0.14)],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('How can we help?'),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                tr('Short guides and videos for everything in the app.'),
                style: TextStyle(color: Colors.white.withValues(alpha: 0.85)),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _search,
                onChanged: (v) => setState(() => _q = v),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: tr('Search, e.g. pay fees'),
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _q.isEmpty
                      ? null
                      : IconButton(
                          tooltip: tr('Clear'),
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => setState(() {
                            _search.clear();
                            _q = '';
                          }),
                        ),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (q.isEmpty && videos.isNotEmpty) ...[
          SectionHeader(tr('Watch and learn')),
          SizedBox(
            height: 150,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: videos.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) =>
                  _VideoCard(guide: videos[i], onTap: () => _open(videos[i])),
            ),
          ),
        ],
        if (found.isEmpty)
          Padding(
            padding: EdgeInsets.only(top: Gap.lg),
            child: Surface(
              child: EmptyState(
                icon: Icons.search_off_rounded,
                title: tr('Nothing found'),
                message: tr('Try another word, or call the school office below.'),
              ),
            ),
          ),
        for (final t in topics.entries) ...[
          SectionHeader(t.key),
          Surface(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (final (i, g) in t.value.indexed) ...[
                  if (i > 0) const Divider(indent: 72, endIndent: 16),
                  _GuideRow(guide: g, onTap: () => _open(g)),
                ],
              ],
            ),
          ),
        ],
        SectionHeader(tr('Still need help?')),
        const _ContactOffice(),
      ],
    );
  }
}

class _VideoCard extends StatelessWidget {
  const _VideoCard({required this.guide, required this.onTap});
  final HelpGuide guide;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = topicColor(guide.topicKey);
    return SizedBox(
      width: 170,
      child: Semantics(
        button: true,
        label: tr('Video: {0}', [guide.title]),
        excludeSemantics: true,
        child: Surface(
          onTap: onTap,
          padding: const EdgeInsets.all(14),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [shade(c, 0.06), shade(c, -0.16)],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 28,
                ),
              ),
              const Spacer(),
              Text(
                guide.title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GuideRow extends StatelessWidget {
  const _GuideRow({required this.guide, required this.onTap});
  final HelpGuide guide;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsetsDirectional.fromSTEB(16, 4, 12, 4),
    leading: IconBadge(topicIcon(guide.topicKey), color: topicColor(guide.topicKey)),
    title: Text(
      guide.title,
      style: const TextStyle(fontWeight: FontWeight.w700),
    ),
    subtitle: guide.summary == null
        ? null
        : Text(guide.summary!, maxLines: 2, overflow: TextOverflow.ellipsis),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (guide.videoUrl != null)
          Pill(tr('Video'), tone: Tone.info, icon: Icons.play_arrow_rounded),
        const Icon(Icons.chevron_right_rounded, color: AppColors.faint),
      ],
    ),
    onTap: onTap,
  );
}

class _ContactOffice extends StatelessWidget {
  const _ContactOffice();

  @override
  Widget build(BuildContext context) {
    final school = AppScope.of(context).session.school;
    return Surface(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          ListTile(
            leading: const IconBadge(
              Icons.chat_bubble_rounded,
              color: AppColors.info,
            ),
            title: Text(
              tr('Ask a teacher'),
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(tr('Open the Messages tab and tap New message.')),
          ),
          if (school?.phone != null) ...[
            const Divider(indent: 72, endIndent: 16),
            ListTile(
              leading: const IconBadge(
                Icons.call_rounded,
                color: AppColors.success,
              ),
              title: Text(
                tr('Call the office'),
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(ltr(school!.phone!)),
              trailing: const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.faint,
              ),
              onTap: () => launchUrl(
                Uri(scheme: 'tel', path: school.phone!.replaceAll(' ', '')),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One guide on its own page.
class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key, required this.guide});
  final HelpGuide guide;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(guide.topic)),
    body: GuideBody(guide: guide),
  );
}

/// One guide: the video, the numbered steps, and "Was this helpful?".
class GuideBody extends StatelessWidget {
  const GuideBody({super.key, required this.guide, this.fromScreen = false});
  final HelpGuide guide;

  /// Opened from a screen's "?" button: offer the rest of the help centre too.
  final bool fromScreen;

  @override
  Widget build(BuildContext context) {
    final c = topicColor(guide.topicKey);
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, 40),
      children: [
        Text(
          guide.title,
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        if (guide.summary != null) ...[
          const SizedBox(height: 6),
          Text(
            guide.summary!,
            style: const TextStyle(color: AppColors.muted, fontSize: 15),
          ),
        ],
        if (guide.videoUrl != null) ...[
          const SizedBox(height: Gap.lg),
          guide.playsHere
              ? HelpVideo(url: guide.videoUrl!, color: c)
              : _VideoLink(url: guide.videoUrl!, color: c),
        ],
        if (guide.steps.isNotEmpty) ...[
          SectionHeader(tr('Step by step')),
          Surface(
            child: Column(
              children: [
                for (final (i, s) in guide.steps.indexed)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: tint(c, 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${i + 1}',
                            style: TextStyle(
                              color: c,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              s,
                              style: const TextStyle(
                                fontSize: 15.5,
                                height: 1.4,
                                color: AppColors.ink,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: Gap.lg),
        _Helpful(guide: guide),
        if (fromScreen) ...[
          const SizedBox(height: Gap.md),
          Center(
            child: TextButton.icon(
              onPressed: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute<void>(builder: (_) => const HelpScreen()),
              ),
              icon: const Icon(Icons.menu_book_rounded),
              label: Text(tr('See all help guides')),
            ),
          ),
        ],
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
      await AppScope.of(context).repo
          .helpFeedback(widget.guide.key, helpful: helpful);
    } catch (e) {
      if (!mounted) return;
      setState(() => _answer = before);
      showSnack(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = _answer;
    return Surface(
      child: Column(
        children: [
          Text(
            a == null
                ? tr('Was this helpful?')
                : (a ? tr('Thank you! Glad it helped.') : tr('Sorry about that.')),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          if (a == false) ...[
            const SizedBox(height: 4),
            Text(
              tr('Message your child\'s teacher or call the office from the Account tab. We will improve this guide.'),
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _Answer(
                label: tr('Yes'),
                icon: Icons.thumb_up_alt_rounded,
                selected: a == true,
                onTap: () => _say(true),
              ),
              const SizedBox(width: 12),
              _Answer(
                label: tr('No'),
                icon: Icons.thumb_down_alt_rounded,
                selected: a == false,
                onTap: () => _say(false),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Answer extends StatelessWidget {
  const _Answer({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => selected
      ? FilledButton.icon(
          onPressed: onTap,
          icon: Icon(icon, size: 18),
          label: Text(label),
        )
      : OutlinedButton.icon(
          onPressed: onTap,
          icon: Icon(icon, size: 18),
          label: Text(label),
        );
}

/// A link to a video somewhere else (YouTube, Vimeo, Google Drive…).
class _VideoLink extends StatelessWidget {
  const _VideoLink({required this.url, required this.color});
  final String url;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: tr('Watch the video'),
    excludeSemantics: true,
    child: Surface(
      onTap: () =>
          launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
      gradient: LinearGradient(
        colors: [shade(color, 0.04), shade(color, -0.16)],
      ),
      child: Row(
        children: [
          Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 44),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Watch the video'),
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
                Text(
                  tr('Opens in your video app'),
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
          Icon(Icons.open_in_new_rounded, color: Colors.white),
        ],
      ),
    ),
  );
}

/// The app's own short screen recordings, played right here. Loads only when tapped,
/// so opening a guide costs no data.
class HelpVideo extends StatefulWidget {
  const HelpVideo({super.key, required this.url, required this.color});
  final String url;
  final Color color;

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
    final url = AppScope.of(context).repo.mediaUrl(widget.url);
    final c = VideoPlayerController.networkUrl(Uri.parse(url));
    setState(() {
      _c = c;
      _failed = false;
    });
    try {
      await c.initialize();
      await c.setVolume(
        0,
      ); // the recordings have no sound; this also lets browsers start them
      await c.play();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    const height = 520.0;
    if (c == null || _failed) {
      return Semantics(
        button: true,
        label: tr('Play the video'),
        excludeSemantics: true,
        child: Surface(
          onTap: _start,
          padding: EdgeInsets.zero,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [shade(widget.color, 0.06), shade(widget.color, -0.2)],
          ),
          child: SizedBox(
            height: 190,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: widget.color,
                      size: 48,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _failed
                        ? tr('Could not play the video. Tap to try again.')
                        : tr('Watch the video'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  if (!_failed)
                    Text(
                      tr('Short and silent, follow the steps below'),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return Surface(
      padding: EdgeInsets.zero,
      color: const Color(0xFF0F172A),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.card),
        child: SizedBox(
          height: height,
          child: !c.value.isInitialized
              ? const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                )
              : VideoStage(
                  controller: c,
                  color: widget.color,
                  onFullScreen: () async {
                    // Full screen gets a player of its own: one video can't be shown in two places.
                    final wasPlaying = c.value.isPlaying;
                    await c.pause();
                    if (!context.mounted) return;
                    final at = await Navigator.of(context)
                        .push<(Duration, bool)>(
                          MaterialPageRoute<(Duration, bool)>(
                            fullscreenDialog: true,
                            builder: (_) => _FullScreenVideo(
                              url: c.dataSource,
                              start: c.value.position,
                              play: wasPlaying,
                              color: widget.color,
                            ),
                          ),
                        );
                    if (at == null) return;
                    await c.seekTo(at.$1);
                    if (at.$2) await c.play();
                  },
                ),
        ),
      ),
    );
  }
}

/// The playing video: tap to pause or play again, drag the bar to jump.
class VideoStage extends StatelessWidget {
  const VideoStage({
    super.key,
    required this.controller,
    required this.color,
    this.onFullScreen,
  });
  final VideoPlayerController controller;
  final Color color;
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
              child: AspectRatio(
                aspectRatio: v.aspectRatio,
                child: VideoPlayer(c),
              ),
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
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    ended ? Icons.replay_rounded : Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 40,
                  ),
                ),
              ),
            if (onFullScreen != null)
              PositionedDirectional(
                top: 6,
                end: 6,
                child: IconButton(
                  tooltip: tr('Full screen'),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black.withValues(alpha: 0.45),
                  ),
                  icon: const Icon(
                    Icons.fullscreen_rounded,
                    color: Colors.white,
                  ),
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
                colors: VideoProgressColors(
                  playedColor: color,
                  bufferedColor: Colors.white24,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _FullScreenVideo extends StatefulWidget {
  const _FullScreenVideo({
    required this.url,
    required this.start,
    required this.play,
    required this.color,
  });
  final String url;
  final Duration start;
  final bool play;
  final Color color;

  @override
  State<_FullScreenVideo> createState() => _FullScreenVideoState();
}

class _FullScreenVideoState extends State<_FullScreenVideo> {
  late final VideoPlayerController _c = VideoPlayerController.networkUrl(
    Uri.parse(widget.url),
  );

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

  void _close() =>
      Navigator.of(context).pop((_c.value.position, _c.value.isPlaying));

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
        leading: IconButton(
          tooltip: tr('Close'),
          icon: const Icon(Icons.close),
          onPressed: _close,
        ),
      ),
      body: SafeArea(
        child: _c.value.isInitialized
            ? VideoStage(controller: _c, color: widget.color)
            : const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
      ),
    ),
  );
}
