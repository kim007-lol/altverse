import 'package:flutter_test/flutter_test.dart';
import 'package:au_reader/core/constants/api_constants.dart';
import 'package:au_reader/features/author/studio/classic_fase6_logic.dart';
import 'package:au_reader/features/shared/providers/notification_provider.dart';
import 'package:au_reader/features/shared/utils/notification_navigator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('parseNotificationData parses maps and JSON strings', () {
    expect(parseNotificationData({'series_id': 7}), {'series_id': 7});
    expect(parseNotificationData('{"series_id":8,"episode_id":12}'), {
      'series_id': 8,
      'episode_id': 12,
    });
    expect(parseNotificationData('invalid-json'), isEmpty);
  });

  test('resolveNotificationTarget resolves reader, author, and admin backlinks', () {
    expect(
      resolveNotificationTarget({
        'type': 'new_episode',
        'data': {'series_id': 5, 'episode_id': 11},
      })?.routeKey,
      'reading:5:11',
    );
    expect(
      resolveNotificationTarget({
        'type': 'new_series',
        'data': {'series_id': 9, 'author_id': 42},
      })?.routeKey,
      'series:9',
    );
    expect(
      resolveNotificationTarget({
        'type': 'new_follower',
        'data': {'follower_id': 10, 'action_url': '/u/10'},
      })?.routeKey,
      'reader_profile:10',
    );
    expect(
      resolveNotificationTarget({
        'type': 'announcement',
        'data': {'category': 'withdrawal_processed'},
      })?.routeKey,
      'withdrawals',
    );
    expect(
      resolveNotificationTarget({
        'type': 'announcement',
        'data': {'category': 'author_pro_activated'},
      })?.routeKey,
      'author_pro',
    );
    expect(
      resolveNotificationTarget({
        'type': 'custom_admin',
        'data': {'action_url': '/series/77'},
      })?.routeKey,
      'series:77',
    );
    expect(
      resolveNotificationTarget({
        'type': 'custom_admin',
        'data': {'action_url': 'https://altverse.web.id/series/5/2?panel=pan-1'},
      })?.routeKey,
      'reading:5:2',
    );
    expect(
      resolveNotificationTarget({
        'type': 'custom_admin',
        'data': {'action_url': 'https://altverse.web.id/author-profile/42'},
      })?.routeKey,
      'author_profile:42',
    );
    expect(
      resolveNotificationTarget({
        'type': 'custom_admin',
        'data': {'action_url': 'https://evil.example/series/1'},
      }),
      isNull,
    );
  });

  test('Canonical share URLs target altverse.web.id without legacy domains', () {
    expect(
      ApiConstants.seriesShareUrl('senja-kampus'),
      'https://altverse.web.id/series/senja-kampus',
    );
    expect(
      ApiConstants.seriesShareUrl('', fallbackId: 12),
      'https://altverse.web.id/series/12',
    );
    expect(
      ApiConstants.episodeShareUrl('senja-kampus', 1.0, panelUid: 'pan-1'),
      'https://altverse.web.id/series/senja-kampus/1?panel=pan-1',
    );
    expect(
      ApiConstants.episodeShareUrl('', null, fallbackSeriesId: 5, fallbackEpisodeId: 11),
      'https://altverse.web.id/series/5/11',
    );
    expect(
      ApiConstants.authorProfileShareUrl(42),
      'https://altverse.web.id/author-profile/42',
    );
    expect(
      ApiConstants.readerProfileShareUrl(7),
      'https://altverse.web.id/u/7',
    );
  });

  test('NotificationProvider unwraps ws/hub.go notification frame', () {
    final provider = NotificationProvider();
    addTearDown(provider.dispose);

    provider.handleWebSocketMessageForTest(
      '{"type":"notification","data":{"id":99,"type":"new_follower","title":"Rina mulai mengikuti kamu!","body":"Reader Rina kini mengikuti profil authormu.","data":{"follower_id":10,"follower_name":"Rina","action_url":"/u/10"}}}',
    );

    final popup = provider.activePopup;
    expect(popup, isNotNull);
    expect(popup!.serverId, 99);
    expect(popup.type, 'new_follower');
    expect(popup.title, 'Rina started following you!');
    expect(popup.data['follower_id'], 10);
    expect(provider.unreadCount, 1);
  });

  test('ClassicFase6Logic.sanitizeText strips em dash characters', () {
    expect(ClassicFase6Logic.sanitizeText('Teks \u2014 bersih'), 'Teks - bersih');
  });

  test('foreground push catch-up and repeated realtime frames do not count the same alert twice', () {
    final provider = NotificationProvider();
    addTearDown(provider.dispose);
    const frame = '{"type":"notification","data":{"id":99,"type":"new_follower","title":"Fixture","data":{"follower_id":10}}}';
    provider.handleWebSocketMessageForTest(frame);
    provider.dismissPopup();
    provider.handleWebSocketMessageForTest(frame);
    expect(provider.unreadCount, 1);
    expect(provider.activePopup, isNull);
  });
}
