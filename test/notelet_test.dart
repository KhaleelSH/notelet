import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notelet/notelet.dart';
import 'package:notelet/src/media_note_item_image_view.dart';
import 'package:notelet/src/media_note_item_video_view.dart';
import 'package:notelet/src/sheet_content.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

const testImageAsset = 'assets/release_notes/archive.png';
const testVideoAsset = 'assets/release_notes/demo.mp4';
const testVideoUrl = 'https://example.com/demo.mp4';
const lightVideoAsset = 'assets/release_notes/tour_light.mp4';
const darkVideoAsset = 'assets/release_notes/tour_dark.mp4';

const notes = [
  NoteletVersionNotes(
    version: '1.2.0',
    items: [
      NoteletVersionNoteItem.list(
        title: "What's new",
        rows: [
          NoteletListRow(
            icon: Icons.auto_fix_high,
            title: 'New editor tools',
            description: 'More formatting options with less taps.',
          ),
        ],
      ),
      NoteletVersionNoteItem.list(
        title: 'Privacy',
        rows: [
          NoteletListRow(
            icon: Icons.shield,
            title: 'Privacy update',
            description: 'Sensitive data handling is now stricter.',
          ),
        ],
      ),
    ],
  ),
  NoteletVersionNotes(
    version: '1.1.0',
    items: [
      NoteletVersionNoteItem.image(
        image: NoteletMediaSource.asset(testImageAsset),
        title: 'Journal Archive',
        description: 'Archive entries without deleting them.',
      ),
      NoteletVersionNoteItem.image(
        image: NoteletMediaSource.network('https://example.com/demo.jpg'),
        title: 'Feature demo',
        description: 'See the flow in action.',
      ),
      NoteletVersionNoteItem.video(
        video: NoteletMediaSource.asset(testVideoAsset),
        title: 'Offline tour',
        description: 'Bundled with the app.',
      ),
      NoteletVersionNoteItem.video(
        video: NoteletMediaSource.network(testVideoUrl),
        title: 'Online tour',
        description: 'Streamed when shown.',
      ),
    ],
  ),
  NoteletVersionNotes(
    version: '1.0.1',
    items: [
      NoteletVersionNoteItem.video(
        video: NoteletMediaSource.network('https://example.com/broken.mp4'),
        title: 'Broken tour',
        description: 'Fails to load.',
      ),
    ],
  ),
];

/// Notes with a single list of [rows] rows.
List<NoteletVersionNotes> listNotes(int rows) => [
  NoteletVersionNotes(
    version: '3.0.0',
    items: [
      NoteletVersionNoteItem.list(
        title: 'Everything',
        rows: [
          for (var row = 1; row <= rows; row++)
            NoteletListRow(
              icon: Icons.star,
              title: 'Row $row',
              description: 'Details.',
            ),
        ],
      ),
    ],
  ),
];

/// A list too long to fit in the sheet.
final tallNotes = listNotes(12);

/// Notes for the current version with [pages] pages, the second of them a
/// video of [video], built anew on every call like an app's build method
/// builds them.
List<NoteletVersionNotes> themedNotes({
  String video = lightVideoAsset,
  int pages = 3,
}) => [
  NoteletVersionNotes(
    version: '1.2.0',
    items: [
      for (var page = 1; page <= pages; page++)
        if (page == 2)
          NoteletVersionNoteItem.video(
            video: NoteletMediaSource.asset(video),
            title: 'Tour',
            description: 'A video for the theme.',
          )
        else
          NoteletVersionNoteItem.list(
            title: 'Notes $page',
            rows: [
              NoteletListRow(
                icon: Icons.star,
                title: 'Row on page $page',
                description: 'Details.',
              ),
            ],
          ),
    ],
  ),
];

const storage = NoteletStorage();

Widget buildApp({
  required Widget child,
  ScrollBehavior? scrollBehavior,
  ThemeData? darkTheme,
}) => DefaultAssetBundle(
  bundle: _TestAssetBundle(),
  child: MaterialApp(
    scrollBehavior: scrollBehavior,
    darkTheme: darkTheme,
    home: child,
  ),
);

/// A scroll behavior whose [shouldNotify] only accepts its own type, as
/// [ScrollBehavior] subclasses may declare.
class _StrictScrollBehavior extends MaterialScrollBehavior {
  const _StrictScrollBehavior();

  @override
  bool shouldNotify(covariant _StrictScrollBehavior oldDelegate) => false;
}

/// Serves [testImageAsset] the way an app serves its bundled assets.
class _TestAssetBundle extends CachingAssetBundle {
  /// A transparent 1×1 PNG.
  static final _png = Uint8List.fromList(const [
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
    0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
    0x0B, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x60, 0x00, 0x02, 0x00,
    0x00, 0x05, 0x00, 0x01, 0x7A, 0x5E, 0xAB, 0x3F, 0x00, 0x00, 0x00, 0x00,
    0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
  ]);

  @override
  Future<ByteData> load(String key) async {
    return switch (key) {
      'AssetManifest.bin' => const StandardMessageCodec().encodeMessage({
        testImageAsset: [
          {'asset': testImageAsset},
        ],
      })!,
      testImageAsset => ByteData.sublistView(_png),
      _ => throw FlutterError('Unable to load asset: $key'),
    };
  }
}

void setScreenSize(
  WidgetTester tester,
  Size size, {
  EdgeInsets padding = EdgeInsets.zero,
}) {
  const devicePixelRatio = 3.0;
  final physicalPadding = FakeViewPadding(
    left: padding.left * devicePixelRatio,
    top: padding.top * devicePixelRatio,
    right: padding.right * devicePixelRatio,
    bottom: padding.bottom * devicePixelRatio,
  );
  tester.view
    ..devicePixelRatio = devicePixelRatio
    ..physicalSize = size * devicePixelRatio
    ..padding = physicalPadding
    ..viewPadding = physicalPadding;
  addTearDown(tester.view.reset);
}

/// An iPhone 17 Pro, with its status bar and home indicator.
void setPhoneScreen(WidgetTester tester) {
  setScreenSize(
    tester,
    const Size(402, 874),
    padding: const EdgeInsets.only(top: 62, bottom: 34),
  );
}

/// The sheet's own [Material], which paints its background.
Finder findSheet() => find
    .ancestor(of: find.byType(PageView), matching: find.byType(Material))
    .last;

/// The grabber at the top of the sheet.
Finder findDragIndicator() => find.byWidgetPredicate(
  (widget) => widget.runtimeType.toString() == '_DragIndicator',
);

/// The height of the sheet on screen.
double sheetHeight(WidgetTester tester) =>
    tester.getSize(find.byType(PageView)).height;

/// The scroll position of the only page.
ScrollPosition pagePosition(WidgetTester tester) => tester
    .state<ScrollableState>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
    )
    .position;

/// How visible the page showing [text] is.
double pageOpacity(WidgetTester tester, String text) => tester
    .widget<AnimatedOpacity>(
      find
          .ancestor(
            // The next page is built, but off screen.
            of: find.text(text, skipOffstage: false),
            matching: find.byType(AnimatedOpacity, skipOffstage: false),
          )
          .first,
    )
    .opacity;

/// What's left of an iPhone 17 Pro's screen below its status bar.
const phoneFullHeight = 874.0 - 62 - 8;

/// The color of the button in the sheet's corner.
Color? buttonColor(WidgetTester tester) => tester
    .widget<FilledButton>(find.byType(FilledButton))
    .style!
    .backgroundColor!
    .resolve({});

/// What the open sheet's barrier dims the screen with.
Color? barrierColor(WidgetTester tester) =>
    tester.widget<ModalBarrier>(find.byType(ModalBarrier).last).color;

/// The source of the only video, wherever its page is.
NoteletMediaSource videoSource(WidgetTester tester) => tester
    .widget<MediaNoteItemVideoView>(
      find.byType(MediaNoteItemVideoView, skipOffstage: false),
    )
    .video;

/// The player [FakeVideoPlayerPlatform] opened for the asset [name].
int videoPlayer(String name) =>
    videoPlatform.dataSources.indexWhere((source) => source.asset == name);

/// Storage whose read of the seen version waits for [seenVersion].
class _SlowStorage extends NoteletStorage {
  final seenVersion = Completer<String?>();

  @override
  Future<String?> getLatestSeenAppVersion() => seenVersion.future;
}

/// Opens every video instantly, except URLs containing "broken", and records
/// what it was asked to open and play.
class FakeVideoPlayerPlatform extends VideoPlayerPlatform {
  final dataSources = <DataSource>[];
  final playing = <int>{};
  final _events = <int, StreamController<VideoEvent>>{};

  /// Whether [play] fails.
  bool failPlay = false;

  /// Whether videos opened from now on keep loading until [finishLoading].
  bool holdLoading = false;

  void finishLoading(int playerId) => _events[playerId]!.add(_initialized);

  static final _initialized = VideoEvent(
    eventType: VideoEventType.initialized,
    duration: const Duration(seconds: 3),
    size: const Size(720, 720),
  );

  /// Breaks a video that already opened, like a stream that drops.
  void failPlayback(int playerId) => _events[playerId]!.addError(
    PlatformException(code: 'failed', message: 'Dropped'),
  );

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final playerId = dataSources.length;
    dataSources.add(options.dataSource);
    final events = _events[playerId] = StreamController<VideoEvent>(
      // Without a handler, cancelling completes outside the test's fake
      // async, so a player's controller would only get to dispose() once the
      // test ends.
      onCancel: () async {},
    );
    if (options.dataSource.uri?.contains('broken') ?? false) {
      events.addError(PlatformException(code: 'failed', message: 'Broken'));
    } else if (!holdLoading) {
      events.add(_initialized);
    }
    return playerId;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _events[playerId]!.stream;

  @override
  Future<void> dispose(int playerId) async {
    playing.remove(playerId);
    await _events.remove(playerId)?.close();
  }

  @override
  Future<void> play(int playerId) async {
    if (failPlay) {
      throw PlatformException(code: 'failed', message: "Can't play");
    }

    playing.add(playerId);
  }

  @override
  Future<void> pause(int playerId) async => playing.remove(playerId);

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> seekTo(int playerId, Duration position) async {}

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const SizedBox.expand();
}

late FakeVideoPlayerPlatform videoPlatform;

void main() {
  setUp(() {
    VideoPlayerPlatform.instance = videoPlatform = FakeVideoPlayerPlatform();
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    PackageInfo.setMockInitialValues(
      appName: 'Example',
      packageName: 'com.example.app',
      version: '1.2.0',
      buildNumber: '7',
      buildSignature: '',
    );
  });

  group('JSON', () {
    test('decodes list, image and video notes', () {
      final json = jsonDecode('''
            {
              "version": "1.2.0",
              "items": [
                {
                  "type": "list",
                  "title": "What's new",
                  "rows": [{"icon": "sparkles", "title": "Polish", "description": "Details."}]
                },
                {
                  "type": "image",
                  "url": "https://example.com/demo.jpg",
                  "title": "Demo",
                  "description": "The flow."
                },
                {
                  "type": "image",
                  "asset": "assets/archive.png",
                  "title": "Archive",
                  "description": "Old entries."
                },
                {
                  "type": "video",
                  "url": "https://example.com/demo.mp4",
                  "title": "Tour",
                  "description": "Online."
                },
                {
                  "type": "video",
                  "asset": "assets/demo.mp4",
                  "title": "Offline tour",
                  "description": "Bundled."
                }
              ]
            }
          ''') as Map<String, Object?>;

      final versionNotes = NoteletVersionNotes.fromJson(
        json,
        iconResolver: (name) => name == 'sparkles' ? Icons.star : Icons.error,
      );

      expect(versionNotes.version, '1.2.0');

      final [
        list as NoteletListNoteItem,
        network as NoteletImageNoteItem,
        asset as NoteletImageNoteItem,
        networkVideo as NoteletVideoNoteItem,
        assetVideo as NoteletVideoNoteItem,
      ] = versionNotes.items;

      expect(list.title, "What's new");
      expect(list.rows.single.icon, Icons.star);
      expect(list.rows.single.title, 'Polish');
      expect(
        network.image,
        const NoteletMediaSource.network('https://example.com/demo.jpg'),
      );
      expect(network.title, 'Demo');
      expect(asset.image, const NoteletMediaSource.asset('assets/archive.png'));
      expect(asset.description, 'Old entries.');
      expect(
        networkVideo.video,
        const NoteletMediaSource.network('https://example.com/demo.mp4'),
      );
      expect(networkVideo.title, 'Tour');
      expect(
        assetVideo.video,
        const NoteletMediaSource.asset('assets/demo.mp4'),
      );
      expect(assetVideo.description, 'Bundled.');
    });

    test('falls back to a default icon without a resolver', () {
      final row = NoteletListRow.fromJson({
        'icon': 'sparkles',
        'title': 'Polish',
        'description': 'Details.',
      });

      expect(row.icon, noteletFallbackIcon);
    });

    test('rejects unknown note types', () {
      expect(
        () => NoteletVersionNoteItem.fromJson({'type': 'poll'}),
        throwsFormatException,
      );
    });

    test('rejects media without exactly one of url and asset', () {
      for (final type in ['image', 'video']) {
        for (final source in [
          <String, Object?>{},
          {'url': 'https://example.com/a', 'asset': 'assets/a'},
        ]) {
          expect(
            () => NoteletVersionNoteItem.fromJson({
              'type': type,
              'title': 'A',
              'description': 'B',
              ...source,
            }),
            throwsFormatException,
          );
        }
      }
    });
  });

  group('NoteletPresentedVersion', () {
    test('compares specific versions by value', () {
      expect(
        const NoteletPresentedVersion.v('1.0'),
        const NoteletPresentedVersion.v('1.0'),
      );
      expect(
        const NoteletPresentedVersion.v('1.0'),
        isNot(const NoteletPresentedVersion.v('1.1')),
      );
      expect(
        NoteletPresentedVersion.current,
        isNot(const NoteletPresentedVersion.v('1.2.0')),
      );
    });
  });

  group('NoteletStorage', () {
    test('marks, reads and resets the seen version', () async {
      expect(await storage.getLatestSeenAppVersion(), isNull);

      await storage.markCurrentVersionAsSeen();
      expect(await storage.getLatestSeenAppVersion(), '1.2.0');

      await storage.resetSeenVersion();
      expect(await storage.getLatestSeenAppVersion(), isNull);
    });
  });

  group('showNoteletSheet', () {
    Future<BuildContext> pumpApp(WidgetTester tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        buildApp(
          child: Builder(
            builder: (builderContext) {
              context = builderContext;
              return const Scaffold();
            },
          ),
        ),
      );
      return context;
    }

    Future<Future<bool>> show(
      WidgetTester tester, {
      List<NoteletVersionNotes> notes = notes,
      NoteletPresentedVersion version = NoteletPresentedVersion.current,
      NoteletConfiguration configuration = const NoteletConfiguration(),
    }) async {
      final context = await pumpApp(tester);
      // Images decode outside the test's fake clock, so load the asset up
      // front; a loading spinner would keep the sheet from settling.
      await tester.runAsync(
        () => precacheImage(const AssetImage(testImageAsset), context),
      );

      final result = showNoteletSheet(
        context: context,
        notes: notes,
        version: version,
        configuration: configuration,
      );
      await tester.pumpAndSettle();

      return result;
    }

    Future<void> showPage(
      WidgetTester tester,
      int page, {
      required NoteletPresentedVersion version,
      NoteletConfiguration configuration = const NoteletConfiguration(),
    }) async {
      await show(tester, version: version, configuration: configuration);
      for (var i = 0; i < page; i++) {
        await tester.tap(find.byTooltip('Next'));
        await tester.pumpAndSettle();
      }
    }

    testWidgets('pages through notes and marks the current version as seen', (
      tester,
    ) async {
      final result = await show(tester);

      expect(find.text("What's new"), findsOneWidget);
      expect(find.text('New editor tools'), findsOneWidget);
      expect(find.bySemanticsLabel('Page 1 of 2'), findsOneWidget);

      await tester.tap(find.byTooltip('Next'));
      await tester.pumpAndSettle();

      expect(find.text('Privacy update'), findsOneWidget);
      expect(find.bySemanticsLabel('Page 2 of 2'), findsOneWidget);
      expect(await storage.getLatestSeenAppVersion(), isNull);

      await tester.tap(find.byTooltip('Done'));
      await tester.pumpAndSettle();

      expect(find.text('Privacy update'), findsNothing);
      expect(await result, isTrue);
      expect(await storage.getLatestSeenAppVersion(), '1.2.0');
    });

    testWidgets('skips the current version once it has been seen', (
      tester,
    ) async {
      await storage.markCurrentVersionAsSeen();

      final result = await show(tester);

      expect(find.text("What's new"), findsNothing);
      expect(await result, isFalse);
    });

    testWidgets('shows a specific version without marking it seen', (
      tester,
    ) async {
      final result = await show(
        tester,
        version: const NoteletPresentedVersion.v('1.2.0'),
      );

      expect(find.text("What's new"), findsOneWidget);

      // Dismiss by tapping the barrier above the sheet.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(await result, isTrue);
      expect(await storage.getLatestSeenAppVersion(), isNull);
    });

    testWidgets('shows a specific version even after it was seen', (
      tester,
    ) async {
      await storage.markCurrentVersionAsSeen();

      await show(tester, version: const NoteletPresentedVersion.v('1.2.0'));

      expect(find.text("What's new"), findsOneWidget);
    });

    testWidgets('is a bottom sheet on phones that drags down to dismiss', (
      tester,
    ) async {
      setScreenSize(tester, const Size(402, 874));
      final result = await show(tester);

      final sheetSize = tester.getSize(find.byType(PageView));
      expect(sheetSize.width, 402);
      expect(sheetSize.height, moreOrLessEquals((874 - 8) * 0.85));

      // A short, slow drag springs back.
      await tester.timedDrag(
        find.text("What's new"),
        const Offset(0, 60),
        const Duration(milliseconds: 600),
      );
      await tester.pumpAndSettle();

      expect(find.text("What's new"), findsOneWidget);

      await tester.timedDrag(
        find.text("What's new"),
        const Offset(0, 500),
        const Duration(milliseconds: 500),
      );
      await tester.pumpAndSettle();

      expect(find.text("What's new"), findsNothing);
      expect(await result, isTrue);
      expect(await storage.getLatestSeenAppVersion(), '1.2.0');
    });

    testWidgets('opens at its smallest detent and drags between detents', (
      tester,
    ) async {
      setPhoneScreen(tester);
      await show(tester);
      const slowly = Duration(milliseconds: 600);

      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight * 0.85));

      // Released closer to the next detent, the sheet settles there.
      await tester.timedDrag(
        find.text("What's new"),
        const Offset(0, -100),
        slowly,
      );
      await tester.pumpAndSettle();

      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight));
      expect(tester.getRect(findSheet()).top, moreOrLessEquals(62 + 8));

      // Released closer to the detent it came from, it springs back.
      await tester.timedDrag(
        find.text("What's new"),
        const Offset(0, 50),
        slowly,
      );
      await tester.pumpAndSettle();

      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight));

      await tester.timedDrag(
        find.text("What's new"),
        const Offset(0, 100),
        slowly,
      );
      await tester.pumpAndSettle();

      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight * 0.85));
      expect(find.text("What's new"), findsOneWidget);
    });

    testWidgets('flings to the next detent, and past it when flung hard', (
      tester,
    ) async {
      setPhoneScreen(tester);
      final result = await show(tester);

      await tester.fling(find.text("What's new"), const Offset(0, -100), 1500);
      await tester.pumpAndSettle();

      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight));

      await tester.fling(find.text("What's new"), const Offset(0, 100), 1500);
      await tester.pumpAndSettle();

      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight * 0.85));

      await tester.fling(find.text("What's new"), const Offset(0, -100), 1500);
      await tester.pumpAndSettle();
      await tester.fling(find.text("What's new"), const Offset(0, 100), 5000);
      await tester.pumpAndSettle();

      expect(find.byType(PageView), findsNothing);
      expect(await result, isTrue);
    });

    testWidgets('rests at the configured detents', (tester) async {
      setPhoneScreen(tester);
      await show(
        tester,
        configuration: const NoteletConfiguration(
          // In any order, and with duplicates.
          detents: [
            NoteletSheetDetent.large,
            NoteletSheetDetent.medium,
            NoteletSheetDetent.fraction(0.5),
          ],
        ),
      );

      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight * 0.5));

      await tester.timedDrag(
        find.text("What's new"),
        const Offset(0, -260),
        const Duration(milliseconds: 600),
      );
      await tester.pumpAndSettle();

      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight));
    });

    testWidgets('stays at its only detent', (tester) async {
      setPhoneScreen(tester);
      await show(
        tester,
        configuration: const NoteletConfiguration(
          detents: [NoteletSheetDetent.fraction(0.6)],
        ),
      );

      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight * 0.6));

      await tester.fling(find.text("What's new"), const Offset(0, -100), 1500);
      await tester.pumpAndSettle();

      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight * 0.6));
    });

    testWidgets('uses the default detents when given none', (tester) async {
      setPhoneScreen(tester);
      await show(
        tester,
        configuration: const NoteletConfiguration(detents: []),
      );

      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight * 0.85));
    });

    testWidgets('keeps its detent through a rotation', (tester) async {
      setPhoneScreen(tester);
      await show(tester);
      await tester.fling(find.text("What's new"), const Offset(0, -100), 1500);
      await tester.pumpAndSettle();

      // Landscape has the one height.
      setScreenSize(
        tester,
        const Size(874, 402),
        padding: const EdgeInsets.fromLTRB(62, 0, 62, 20),
      );
      await tester.pump();

      expect(
        tester.getRect(find.byType(PageView)),
        const Rect.fromLTRB(62, 8, 874 - 62, 402),
      );

      setPhoneScreen(tester);
      await tester.pump();

      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight));

      // The smaller detent is still there to drag down to.
      await tester.fling(find.text("What's new"), const Offset(0, 100), 1500);
      await tester.pumpAndSettle();

      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight * 0.85));
    });

    testWidgets('grows to its largest detent before its content scrolls', (
      tester,
    ) async {
      setPhoneScreen(tester);
      await show(
        tester,
        notes: tallNotes,
        version: const NoteletPresentedVersion.v('3.0.0'),
      );
      const slowly = Duration(milliseconds: 600);

      expect(pagePosition(tester).maxScrollExtent, greaterThan(0));

      await tester.timedDrag(find.text('Row 1'), const Offset(0, -100), slowly);
      await tester.pumpAndSettle();

      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight));
      expect(pagePosition(tester).pixels, 0);

      await tester.timedDrag(find.text('Row 1'), const Offset(0, -100), slowly);
      await tester.pumpAndSettle();

      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight));
      expect(pagePosition(tester).pixels, greaterThan(0));
    });

    testWidgets('keeps growing when its content stops overflowing on the way', (
      tester,
    ) async {
      setPhoneScreen(tester);
      // Too long for the smallest detent, but not for the largest.
      await show(
        tester,
        notes: listNotes(6),
        version: const NoteletPresentedVersion.v('3.0.0'),
      );

      final overflow = pagePosition(tester).maxScrollExtent;

      expect(overflow, greaterThan(0));

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Row 1')),
      );
      for (var i = 0; i < 12; i++) {
        await gesture.moveBy(const Offset(0, -10));
        await tester.pump();
      }
      final grown = sheetHeight(tester);

      // Tall enough for the content by now, and still following the finger.
      expect(grown, greaterThan(phoneFullHeight * 0.85 + overflow));
      expect(pagePosition(tester).maxScrollExtent, 0);

      await gesture.moveBy(const Offset(0, -10));
      await tester.pump();

      expect(sheetHeight(tester), moreOrLessEquals(grown + 10));

      // On past the largest detent, where there is nothing left to grow into.
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, -10));
        await tester.pump();
      }

      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight));

      await gesture.up();
      await tester.pumpAndSettle();

      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight));
    });

    testWidgets('follows a drag back up after a rotation', (tester) async {
      setPhoneScreen(tester);
      await show(
        tester,
        notes: tallNotes,
        version: const NoteletPresentedVersion.v('3.0.0'),
      );
      setScreenSize(
        tester,
        const Size(874, 402),
        padding: const EdgeInsets.fromLTRB(62, 0, 62, 20),
      );
      await tester.pump();

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Row 1')),
      );
      for (var i = 0; i < 4; i++) {
        await gesture.moveBy(const Offset(0, 30));
        await tester.pump();
      }
      final pulledDown = tester.getRect(findSheet()).top;

      expect(pulledDown, greaterThan(8 + 30));

      await gesture.moveBy(const Offset(0, -20));
      await tester.pump();

      expect(
        tester.getRect(findSheet()).top,
        moreOrLessEquals(pulledDown - 20),
      );
      expect(pagePosition(tester).pixels, 0);

      await gesture.up();
      await tester.pumpAndSettle();

      expect(tester.getRect(findSheet()).top, moreOrLessEquals(8));
    });

    testWidgets('keeps its detent when dragged while rotated', (tester) async {
      setPhoneScreen(tester);
      await show(tester);
      await tester.fling(find.text("What's new"), const Offset(0, -100), 1500);
      await tester.pumpAndSettle();
      setScreenSize(
        tester,
        const Size(874, 402),
        padding: const EdgeInsets.fromLTRB(62, 0, 62, 20),
      );
      await tester.pump();

      // Pulled down a little and let go, the sheet springs back.
      await tester.timedDrag(
        find.byType(PageView),
        const Offset(0, 60),
        const Duration(milliseconds: 600),
      );
      await tester.pumpAndSettle();

      expect(tester.getRect(findSheet()).top, moreOrLessEquals(8));

      setPhoneScreen(tester);
      await tester.pump();

      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight));
    });

    testWidgets('scrolls its content at any detent when not dragged', (
      tester,
    ) async {
      setPhoneScreen(tester);
      await show(
        tester,
        notes: tallNotes,
        version: const NoteletPresentedVersion.v('3.0.0'),
      );

      // Like a screen reader or the keyboard does.
      unawaited(
        pagePosition(tester).animateTo(
          100,
          duration: const Duration(milliseconds: 100),
          curve: Curves.linear,
        ),
      );
      await tester.pumpAndSettle();

      expect(pagePosition(tester).pixels, 100);
      expect(sheetHeight(tester), moreOrLessEquals(phoneFullHeight * 0.85));
    });

    testWidgets('stretches past its largest detent without leaving the bottom '
        'edge', (tester) async {
      setPhoneScreen(tester);
      await show(tester);

      // Just below the status bar.
      const restingTop = 62.0 + 8;
      // One large move, like a fast drag, then a few more.
      final gesture = await tester.startGesture(
        tester.getCenter(find.text("What's new")),
      );
      await gesture.moveBy(const Offset(0, -40));
      await gesture.moveBy(const Offset(0, -60));
      for (var i = 0; i < 5; i++) {
        await gesture.moveBy(const Offset(0, -40));
      }
      await tester.pump();

      final stretched = tester.getRect(findSheet());
      expect(stretched.top, lessThan(restingTop));
      expect(stretched.top, greaterThan(restingTop - 12));
      expect(stretched.bottom, greaterThanOrEqualTo(874));

      await gesture.up();
      await tester.pumpAndSettle();

      expect(tester.getRect(findSheet()).top, moreOrLessEquals(restingTop));
    });

    testWidgets('has the page indicator in the middle and the button in the '
        'corner', (tester) async {
      setPhoneScreen(tester);
      await show(tester);

      // The home indicator doesn't push them up.
      expect(
        tester.getRect(find.byType(FilledButton)),
        const Rect.fromLTWH(402 - 16 - 50, 874 - 16 - 50, 50, 50),
      );
      expect(
        tester.getCenter(find.bySemanticsLabel('Page 1 of 2')),
        const Offset(402 / 2, 874 - 16 - 25),
      );
      expect(find.byIcon(Icons.arrow_forward), findsOneWidget);
      expect(find.byIcon(Icons.check), findsNothing);

      await tester.tap(find.byTooltip('Next'));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.arrow_forward), findsNothing);
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(find.byTooltip('Done'), findsOneWidget);
    });

    testWidgets('has no page indicator for a single page', (tester) async {
      await show(tester, version: const NoteletPresentedVersion.v('1.0.1'));

      expect(find.bySemanticsLabel(RegExp('Page')), findsNothing);
      expect(find.byIcon(Icons.check), findsOneWidget);
    });

    testWidgets('keeps the button above a navigation bar', (tester) async {
      // Android's three-button navigation.
      setScreenSize(
        tester,
        const Size(412, 915),
        padding: const EdgeInsets.only(top: 24, bottom: 48),
      );
      await show(tester);

      expect(tester.getRect(find.byType(FilledButton)).bottom, 915 - 48);
    });

    testWidgets('centers its indicators across the sheet beside a side bar', (
      tester,
    ) async {
      // iPhone Duo's outer display, with the status bar and camera along the
      // right edge.
      setScreenSize(
        tester,
        const Size(466, 678),
        padding: const EdgeInsets.only(right: 84, bottom: 34),
      );
      await show(tester);

      // The pages and the button clear the status bar...
      final pages = tester.getRect(find.byType(PageView));
      expect(pages.left, 0);
      expect(pages.right, 466 - 84);
      expect(tester.getRect(find.byType(FilledButton)).right, 466 - 84 - 16);

      // ...while the drag indicator and the page indicator center across the
      // sheet.
      expect(tester.getCenter(findDragIndicator()).dx, 466 / 2);
      expect(
        tester.getCenter(find.bySemanticsLabel('Page 1 of 2')).dx,
        466 / 2,
      );
    });

    testWidgets("doesn't inset the card for a side bar it's clear of", (
      tester,
    ) async {
      // iPhone Duo's inner display, unfolded in landscape.
      setScreenSize(
        tester,
        const Size(951, 669),
        padding: const EdgeInsets.only(right: 84, bottom: 20),
      );
      await show(tester);

      final card = tester.getRect(find.byType(PageView));
      expect(card.size, const Size(580, 669 - 2 * 64));
      expect(card.center, const Offset(951 / 2, 669 / 2));
      expect(tester.getRect(find.byType(FilledButton)).right, card.right - 16);
      expect(tester.getCenter(findDragIndicator()).dx, card.center.dx);
      expect(
        tester.getCenter(find.bySemanticsLabel('Page 1 of 2')).dx,
        card.center.dx,
      );
    });

    testWidgets('keeps the card clear of a side bar', (tester) async {
      // Wide enough for the card with its usual margins, but not with ones
      // that clear the bar on either side.
      setScreenSize(
        tester,
        const Size(700, 900),
        padding: const EdgeInsets.only(right: 84),
      );
      await show(tester);

      // A bottom sheet instead.
      final sheet = tester.getRect(find.byType(PageView));
      expect(sheet.left, 0);
      expect(sheet.right, 700 - 84);
      expect(sheet.bottom, 900);

      // A wider window fits the card, centered and clear of the bar.
      setScreenSize(
        tester,
        const Size(800, 900),
        padding: const EdgeInsets.only(right: 84),
      );
      await tester.pumpAndSettle();

      final card = tester.getRect(find.byType(PageView));
      expect(card.size, const Size(580, 650));
      expect(card.center, const Offset(800 / 2, 900 / 2));
      expect(card.right, lessThanOrEqualTo(800 - 84));
    });

    testWidgets('only shows the current page', (tester) async {
      await show(tester);

      expect(pageOpacity(tester, 'New editor tools'), 1);
      expect(pageOpacity(tester, 'Privacy update'), 0);

      await tester.tap(find.byTooltip('Next'));
      await tester.pumpAndSettle();

      expect(pageOpacity(tester, 'New editor tools'), 0);
      expect(pageOpacity(tester, 'Privacy update'), 1);
    });

    testWidgets('caps media and its text at the same width', (tester) async {
      setScreenSize(tester, const Size(1024, 1366));
      await show(tester, version: const NoteletPresentedVersion.v('1.1.0'));

      final media = tester.getRect(find.byType(MediaNoteItemImageView).first);
      expect(media.size, const Size.square(440 - 2 * 16));
      expect(media.center.dx, 1024 / 2);
      expect(
        tester.getRect(find.text('Journal Archive')).left,
        media.left + 30,
      );
      expect(
        tester
            .getRect(find.text('Archive entries without deleting them.'))
            .left,
        media.left + 30,
      );
    });

    testWidgets('shrinks media in narrow windows', (tester) async {
      setScreenSize(tester, const Size(280, 653));
      await show(tester, version: const NoteletPresentedVersion.v('1.1.0'));

      expect(
        tester.getSize(find.byType(MediaNoteItemImageView).first),
        const Size.square(280 - 2 * 16),
      );
    });

    testWidgets("doesn't scroll pages whose content fits", (tester) async {
      // An iPhone 17 Pro Max: media pages overflow the iPhone 17 Pro's sheet by
      // a few points, but fit here.
      setScreenSize(
        tester,
        const Size(440, 956),
        padding: const EdgeInsets.only(top: 62, bottom: 34),
      );
      await show(tester, version: const NoteletPresentedVersion.v('1.1.0'));

      final pageScrollables = find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      );
      expect(pageScrollables, findsWidgets);

      for (final element in pageScrollables.evaluate()) {
        final position = (element as StatefulElement).state as ScrollableState;
        expect(position.position.maxScrollExtent, 0);
      }
    });

    testWidgets('is a full-height bottom sheet on phones in landscape', (
      tester,
    ) async {
      // An iPhone 17 Pro in landscape, wide enough for the card.
      setScreenSize(
        tester,
        const Size(874, 402),
        padding: const EdgeInsets.fromLTRB(62, 0, 62, 20),
      );
      await show(tester);

      // Full height, with the content clear of the notch on either side.
      expect(
        tester.getRect(find.byType(PageView)),
        const Rect.fromLTRB(62, 8, 874 - 62, 402),
      );
    });

    testWidgets('is a centered card on tablets', (tester) async {
      setScreenSize(tester, const Size(1024, 1366));
      await show(tester);

      final sheet = tester.getRect(find.byType(PageView));
      expect(sheet.size, const Size(580, 650));
      expect(sheet.center, const Offset(512, 683));

      // An iPad mini in landscape is still tall enough for a card.
      setScreenSize(tester, const Size(1133, 744));
      await tester.pumpAndSettle();

      final landscapeSheet = tester.getRect(find.byType(PageView));
      expect(landscapeSheet.size, const Size(580, 744 - 2 * 64));
      expect(landscapeSheet.center, const Offset(1133 / 2, 744 / 2));
    });

    testWidgets('shows nothing for a version without notes', (tester) async {
      final result = await show(
        tester,
        version: const NoteletPresentedVersion.v('9.9.9'),
      );

      expect(find.byType(PageView), findsNothing);
      expect(await result, isFalse);
    });

    testWidgets('loads asset images and describes their load state', (
      tester,
    ) async {
      final context = await pumpApp(tester);
      showNoteletSheet(
        context: context,
        notes: notes,
        version: const NoteletPresentedVersion.v('1.1.0'),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(
        find.bySemanticsLabel(
          'Loading image. Journal Archive. '
          'Archive entries without deleting them.',
        ),
        findsOneWidget,
      );

      // Images load and decode outside the test's fake clock, so give them
      // real time between frames.
      final loaded = find.bySemanticsLabel(
        'Image. Journal Archive. Archive entries without deleting them.',
      );
      for (var i = 0; i < 20 && loaded.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }

      expect(loaded, findsOneWidget);

      await tester.tap(find.byTooltip('Next'));
      await tester.pumpAndSettle();

      // flutter_test answers every HTTP request with a 400.
      expect(
        find.bySemanticsLabel(
          'Image failed to load. Feature demo. See the flow in action.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('plays asset and network videos while their page is visible', (
      tester,
    ) async {
      await show(tester, version: const NoteletPresentedVersion.v('1.1.0'));
      for (var page = 0; page < 2; page++) {
        await tester.tap(find.byTooltip('Next'));
        await tester.pumpAndSettle();
      }

      final assetVideo = videoPlatform.dataSources.indexWhere(
        (source) =>
            source.sourceType == DataSourceType.asset &&
            source.asset == testVideoAsset,
      );
      final networkVideo = videoPlatform.dataSources.indexWhere(
        (source) =>
            source.sourceType == DataSourceType.network &&
            source.uri == testVideoUrl,
      );

      expect(assetVideo, isNot(-1));
      expect(networkVideo, isNot(-1));
      expect(
        find.bySemanticsLabel('Video. Offline tour. Bundled with the app.'),
        findsOneWidget,
      );
      expect(videoPlatform.playing, {assetVideo});

      await tester.tap(find.byTooltip('Next'));
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel('Video. Online tour. Streamed when shown.'),
        findsOneWidget,
      );
      expect(videoPlatform.playing, {networkVideo});
    });

    testWidgets('describes videos that fail to load', (tester) async {
      await show(tester, version: const NoteletPresentedVersion.v('1.0.1'));

      expect(
        find.bySemanticsLabel(
          'Video failed to load. Broken tour. Fails to load.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('describes videos that break after loading', (tester) async {
      await showPage(
        tester,
        2,
        version: const NoteletPresentedVersion.v('1.1.0'),
      );
      final assetVideo = videoPlatform.dataSources.indexWhere(
        (source) => source.asset == testVideoAsset,
      );

      videoPlatform.failPlayback(assetVideo);
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel(
          'Video failed to load. Offline tour. Bundled with the app.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('describes videos that fail to play', (tester) async {
      videoPlatform.failPlay = true;

      await showPage(
        tester,
        2,
        version: const NoteletPresentedVersion.v('1.1.0'),
      );

      expect(
        find.bySemanticsLabel(
          'Video failed to load. Offline tour. Bundled with the app.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('uses the configured accessibility labels', (tester) async {
      final configuration = NoteletConfiguration(
        pageIndicatorLabel: (page, pageCount) => 'Seite $page von $pageCount',
        imageLabel: 'Bild',
        videoLabel: 'Film',
      );

      await show(
        tester,
        version: const NoteletPresentedVersion.v('1.1.0'),
        configuration: configuration,
      );

      expect(find.bySemanticsLabel('Seite 1 von 4'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          'Bild. Journal Archive. Archive entries without deleting them.',
        ),
        findsOneWidget,
      );

      for (var page = 0; page < 2; page++) {
        await tester.tap(find.byTooltip('Next'));
        await tester.pumpAndSettle();
      }

      expect(find.bySemanticsLabel('Seite 3 von 4'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Film. Offline tour. Bundled with the app.'),
        findsOneWidget,
      );
    });

    testWidgets('rebuilds mid-drag under a scroll behavior that only '
        'compares its own type', (tester) async {
      setPhoneScreen(tester);
      await tester.pumpWidget(
        buildApp(
          scrollBehavior: const _StrictScrollBehavior(),
          child: const NoteletSheet(
            notes: notes,
            version: NoteletPresentedVersion.current,
            child: Scaffold(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gesture = await tester.startGesture(
        tester.getCenter(find.text("What's new")),
      );
      for (var i = 0; i < 3; i++) {
        await gesture.moveBy(const Offset(0, 20));
        await tester.pump();
      }
      // Resizing rebuilds the sheet, and with it the scroll behavior that the
      // drag put in place.
      setScreenSize(tester, const Size(402, 800));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    testWidgets('keeps the same route animation', (tester) async {
      await show(tester);

      final route = ModalRoute.of(tester.element(find.byType(PageView)))!;
      expect(route.animation, same(route.animation));
    });
  });

  group('NoteletSheet', () {
    testWidgets('presents unseen current notes on first build', (tester) async {
      var dismissCount = 0;

      await tester.pumpWidget(
        buildApp(
          child: NoteletSheet(
            notes: notes,
            version: NoteletPresentedVersion.current,
            onDismiss: () => dismissCount++,
            child: const Scaffold(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text("What's new"), findsOneWidget);

      await tester.tap(find.byTooltip('Next'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Done'));
      await tester.pumpAndSettle();

      expect(find.text('Privacy update'), findsNothing);
      expect(dismissCount, 1);
      expect(await storage.getLatestSeenAppVersion(), '1.2.0');
    });

    testWidgets('presents when the version changes and closes on null', (
      tester,
    ) async {
      final version = ValueNotifier<NoteletPresentedVersion?>(null);
      var dismissCount = 0;

      await tester.pumpWidget(
        buildApp(
          child: ValueListenableBuilder(
            valueListenable: version,
            builder: (context, version, _) => NoteletSheet(
              notes: notes,
              version: version,
              onDismiss: () => dismissCount++,
              configuration: const NoteletConfiguration(
                nextButtonLabel: 'Continue',
                doneButtonLabel: 'Got it',
              ),
              child: const Scaffold(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PageView), findsNothing);

      version.value = const NoteletPresentedVersion.v('1.2.0');
      await tester.pumpAndSettle();

      expect(find.text("What's new"), findsOneWidget);
      expect(find.byTooltip('Continue'), findsOneWidget);

      version.value = null;
      await tester.pumpAndSettle();

      expect(find.byType(PageView), findsNothing);
      expect(dismissCount, 1);
    });

    testWidgets('presents notes that arrive after the first build', (
      tester,
    ) async {
      final remoteNotes = ValueNotifier<List<NoteletVersionNotes>>(const []);

      await tester.pumpWidget(
        buildApp(
          child: ValueListenableBuilder(
            valueListenable: remoteNotes,
            builder: (context, value, _) => NoteletSheet(
              notes: value,
              version: NoteletPresentedVersion.current,
              child: const Scaffold(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PageView), findsNothing);

      remoteNotes.value = notes;
      await tester.pumpAndSettle();

      expect(find.text("What's new"), findsOneWidget);
    });

    testWidgets("doesn't mark the current version as seen when closed on "
        'null', (tester) async {
      final version = ValueNotifier<NoteletPresentedVersion?>(
        NoteletPresentedVersion.current,
      );
      var dismissCount = 0;

      await tester.pumpWidget(
        buildApp(
          child: ValueListenableBuilder(
            valueListenable: version,
            builder: (context, version, _) => NoteletSheet(
              notes: notes,
              version: version,
              onDismiss: () => dismissCount++,
              child: const Scaffold(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text("What's new"), findsOneWidget);

      version.value = null;
      await tester.pumpAndSettle();

      expect(find.byType(PageView), findsNothing);
      expect(dismissCount, 1);
      expect(await storage.getLatestSeenAppVersion(), isNull);

      version.value = NoteletPresentedVersion.current;
      await tester.pumpAndSettle();

      expect(find.text("What's new"), findsOneWidget);
    });

    testWidgets('closes its sheet when removed', (tester) async {
      final showsSheet = ValueNotifier(true);
      var dismissCount = 0;

      await tester.pumpWidget(
        buildApp(
          child: ValueListenableBuilder(
            valueListenable: showsSheet,
            builder: (context, showsSheet, _) => showsSheet
                ? NoteletSheet(
                    notes: notes,
                    version: NoteletPresentedVersion.current,
                    onDismiss: () => dismissCount++,
                    child: const Scaffold(),
                  )
                : const Scaffold(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text("What's new"), findsOneWidget);

      showsSheet.value = false;
      await tester.pumpAndSettle();

      expect(find.byType(PageView), findsNothing);
      expect(dismissCount, 0);
      expect(await storage.getLatestSeenAppVersion(), isNull);
    });

    /// Builds the app anew around a sheet for the current version, with a
    /// configuration built anew too, the way a theme change rebuilds an app.
    Future<void> pumpThemedSheet(
      WidgetTester tester, {
      required List<NoteletVersionNotes> notes,
      Color accentColor = Colors.orange,
      VoidCallback? onDismiss,
      bool settle = true,
    }) async {
      await tester.pumpWidget(
        buildApp(
          child: NoteletSheet(
            notes: notes,
            version: NoteletPresentedVersion.current,
            configuration: NoteletConfiguration(accentColor: accentColor),
            onDismiss: onDismiss,
            child: const Scaffold(),
          ),
        ),
      );

      if (settle) {
        await tester.pumpAndSettle();
      }
    }

    Future<void> goToNextPage(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Next'));
      await tester.pumpAndSettle();
    }

    testWidgets('follows new notes and configuration while open', (
      tester,
    ) async {
      var dismissCount = 0;

      await pumpThemedSheet(
        tester,
        notes: themedNotes(video: lightVideoAsset),
        accentColor: Colors.orange,
        onDismiss: () => dismissCount++,
      );
      await goToNextPage(tester);

      final route = ModalRoute.of(tester.element(find.byType(PageView)));
      final contentState = tester.state(find.byType(NoteletSheetContent));

      expect(
        videoSource(tester),
        const NoteletMediaSource.asset(lightVideoAsset),
      );
      expect(videoPlatform.playing, {videoPlayer(lightVideoAsset)});
      expect(buttonColor(tester), Colors.orange);

      await pumpThemedSheet(
        tester,
        notes: themedNotes(video: darkVideoAsset),
        accentColor: Colors.purple,
        onDismiss: () => dismissCount++,
      );

      // The same sheet, still on the video's page.
      expect(ModalRoute.of(tester.element(find.byType(PageView))), same(route));
      expect(
        tester.state(find.byType(NoteletSheetContent)),
        same(contentState),
      );
      expect(find.bySemanticsLabel('Page 2 of 3'), findsOneWidget);
      expect(pageOpacity(tester, 'Tour'), 1);

      // The new video replaces the old one and plays from its start.
      expect(
        videoSource(tester),
        const NoteletMediaSource.asset(darkVideoAsset),
      );
      expect(videoPlatform.playing, {videoPlayer(darkVideoAsset)});
      expect(
        find.bySemanticsLabel('Video. Tour. A video for the theme.'),
        findsOneWidget,
      );
      expect(buttonColor(tester), Colors.purple);

      // Dismissing works as before.
      await goToNextPage(tester);
      await tester.tap(find.byTooltip('Done'));
      await tester.pumpAndSettle();

      expect(find.byType(PageView), findsNothing);
      expect(dismissCount, 1);
      expect(await storage.getLatestSeenAppVersion(), '1.2.0');
    });

    testWidgets('describes new media as loading until it loads', (
      tester,
    ) async {
      await pumpThemedSheet(tester, notes: themedNotes(video: lightVideoAsset));
      await goToNextPage(tester);

      expect(
        find.bySemanticsLabel('Video. Tour. A video for the theme.'),
        findsOneWidget,
      );

      videoPlatform.holdLoading = true;
      await pumpThemedSheet(
        tester,
        notes: themedNotes(video: darkVideoAsset),
        settle: false,
      );
      // Spinners never settle.
      await tester.pump();
      await tester.pump();

      expect(
        find.bySemanticsLabel('Loading video. Tour. A video for the theme.'),
        findsOneWidget,
      );

      videoPlatform.finishLoading(videoPlayer(darkVideoAsset));
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel('Video. Tour. A video for the theme.'),
        findsOneWidget,
      );
    });

    testWidgets('keeps media playing when built again with equal notes', (
      tester,
    ) async {
      await pumpThemedSheet(tester, notes: themedNotes());
      await goToNextPage(tester);

      final videoState = tester.state(find.byType(MediaNoteItemVideoView));
      final player = videoPlayer(lightVideoAsset);

      final notes = themedNotes();
      await pumpThemedSheet(tester, notes: notes);

      // The sheet took the new notes...
      expect(
        tester
            .widget<NoteletSheetContent>(find.byType(NoteletSheetContent))
            .items,
        same(notes.single.items),
      );

      // ...without loading the video again.
      expect(
        tester.state(find.byType(MediaNoteItemVideoView)),
        same(videoState),
      );
      expect(videoPlatform.dataSources, hasLength(1));
      expect(videoPlatform.playing, {player});
    });

    testWidgets('moves to the last page when new notes have fewer pages', (
      tester,
    ) async {
      var dismissCount = 0;

      await pumpThemedSheet(
        tester,
        notes: themedNotes(pages: 3),
        onDismiss: () => dismissCount++,
      );
      await goToNextPage(tester);
      await goToNextPage(tester);

      expect(find.bySemanticsLabel('Page 3 of 3'), findsOneWidget);

      await pumpThemedSheet(
        tester,
        notes: themedNotes(pages: 2),
        onDismiss: () => dismissCount++,
        settle: false,
      );
      // The frame that shows the new notes, before anything settles.
      await tester.pump();

      expect(find.bySemanticsLabel('Page 2 of 2'), findsOneWidget);
      expect(pageOpacity(tester, 'Tour'), 1);
      expect(find.byTooltip('Done'), findsOneWidget);
      expect(find.byIcon(Icons.check), findsOneWidget);

      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Page 2 of 2'), findsOneWidget);
      expect(pageOpacity(tester, 'Tour'), 1);
      expect(
        tester.getRect(find.byType(MediaNoteItemVideoView)).left,
        greaterThanOrEqualTo(0),
      );

      await tester.tap(find.byTooltip('Done'));
      await tester.pumpAndSettle();

      expect(find.byType(PageView), findsNothing);
      expect(dismissCount, 1);
    });

    testWidgets('keeps its pages when new notes have none for its version', (
      tester,
    ) async {
      await pumpThemedSheet(tester, notes: themedNotes());
      await goToNextPage(tester);

      await pumpThemedSheet(
        tester,
        notes: const [],
        accentColor: Colors.purple,
      );

      expect(find.byType(PageView), findsOneWidget);
      expect(find.bySemanticsLabel('Page 2 of 3'), findsOneWidget);
      expect(pageOpacity(tester, 'Tour'), 1);
      expect(
        videoSource(tester),
        const NoteletMediaSource.asset(lightVideoAsset),
      );
      expect(videoPlatform.playing, {videoPlayer(lightVideoAsset)});
      // The new configuration still applies.
      expect(buttonColor(tester), Colors.purple);
    });

    testWidgets('opens with notes that arrive while it reads the seen '
        'version', (tester) async {
      final slowStorage = _SlowStorage();

      Widget buildSheet(String video) => buildApp(
        child: NoteletSheet(
          notes: themedNotes(video: video),
          version: NoteletPresentedVersion.current,
          storage: slowStorage,
          child: const Scaffold(),
        ),
      );

      await tester.pumpWidget(buildSheet(lightVideoAsset));
      await tester.pump();
      await tester.pumpWidget(buildSheet(darkVideoAsset));
      slowStorage.seenVersion.complete(null);
      await tester.pumpAndSettle();
      await goToNextPage(tester);

      expect(
        videoSource(tester),
        const NoteletMediaSource.asset(darkVideoAsset),
      );
    });

    testWidgets('follows the theme when the platform brightness changes', (
      tester,
    ) async {
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pumpWidget(
        buildApp(
          darkTheme: ThemeData(brightness: Brightness.dark),
          child: Builder(
            builder: (context) {
              final isDark = Theme.of(context).brightness == Brightness.dark;

              return NoteletSheet(
                notes: themedNotes(
                  video: isDark ? darkVideoAsset : lightVideoAsset,
                ),
                version: NoteletPresentedVersion.current,
                configuration: NoteletConfiguration(
                  accentColor: isDark ? Colors.purple : Colors.orange,
                ),
                child: const Scaffold(),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await goToNextPage(tester);

      expect(
        videoSource(tester),
        const NoteletMediaSource.asset(lightVideoAsset),
      );
      expect(buttonColor(tester), Colors.orange);
      expect(barrierColor(tester), const Color(0x33000000));

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Page 2 of 3'), findsOneWidget);
      expect(
        videoSource(tester),
        const NoteletMediaSource.asset(darkVideoAsset),
      );
      expect(videoPlatform.playing, {videoPlayer(darkVideoAsset)});
      expect(buttonColor(tester), Colors.purple);
      expect(barrierColor(tester), const Color(0x7A000000));

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();

      expect(
        videoSource(tester),
        const NoteletMediaSource.asset(lightVideoAsset),
      );
      expect(buttonColor(tester), Colors.orange);
      expect(barrierColor(tester), const Color(0x33000000));
    });
  });
}
