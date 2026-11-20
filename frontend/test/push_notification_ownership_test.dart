import 'dart:async';

import 'package:au_reader/core/services/api_service.dart';
import 'package:au_reader/core/services/push_notification_ownership.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const notification = {
    'id': '91',
    'type': 'new_episode',
    'data': {'series_id': 57},
  };

  test(
    'an owned cold-start notification is marked read before metadata is dispatched',
    () async {
      final events = <String>[];
      await dispatchOwnedPushNotification(
        notification: notification,
        userId: 7,
        isCurrentSession: () => true,
        markRead: (id) async {
          events.add('verify-$id');
          return ApiResponse(success: true, statusCode: 200, message: 'ok');
        },
        onOwned: (value) =>
            events.add('route-${(value['data'] as Map)['series_id']}'),
        onRejected: () => events.add('inbox'),
      );
      expect(events, ['verify-91', 'route-57']);
    },
  );

  test(
    'foreign, already-read and unavailable notifications can only open the current inbox',
    () async {
      for (final failure in [404, 503]) {
        final events = <String>[];
        await dispatchOwnedPushNotification(
          notification: notification,
          userId: 8,
          isCurrentSession: () => true,
          markRead: (_) async => ApiResponse(
            success: false,
            statusCode: failure,
            message: 'unavailable',
          ),
          onOwned: (_) => events.add('old-metadata'),
          onRejected: () => events.add('inbox'),
        );
        expect(events, ['inbox']);
      }
    },
  );

  test(
    'logout or account replacement during ownership verification discards all navigation',
    () async {
      var current = true;
      final result = Completer<ApiResponse>();
      final events = <String>[];
      final pending = dispatchOwnedPushNotification(
        notification: notification,
        userId: 7,
        isCurrentSession: () => current,
        markRead: (_) => result.future,
        onOwned: (_) => events.add('old-metadata'),
        onRejected: () => events.add('inbox'),
      );
      current = false;
      result.complete(
        ApiResponse(success: true, statusCode: 200, message: 'ok'),
      );
      await pending;
      expect(events, isEmpty);
    },
  );

  test(
    'malformed, nonpositive, fractional and missing IDs never reach the API or metadata router',
    () async {
      for (final id in [
        null,
        '',
        '0',
        '-1',
        '1.5',
        1.5,
        '91/read',
        ' 91',
        true,
      ]) {
        var requests = 0;
        final events = <String>[];
        await dispatchOwnedPushNotification(
          notification: {'id': id, 'data': notification['data']},
          userId: 7,
          isCurrentSession: () => true,
          markRead: (_) async {
            requests++;
            return ApiResponse(success: true, statusCode: 200, message: 'ok');
          },
          onOwned: (_) => events.add('old-metadata'),
          onRejected: () => events.add('inbox'),
        );
        expect(requests, 0);
        expect(events, ['inbox']);
      }
    },
  );

  test(
    'a stale session before dispatch never contacts the ownership endpoint',
    () async {
      await dispatchOwnedPushNotification(
        notification: notification,
        userId: 7,
        isCurrentSession: () => false,
        markRead: (_) async => throw StateError('must not request'),
        onOwned: (_) => fail('must not route metadata'),
        onRejected: () => fail('must not route a stale session'),
      );
    },
  );
}
