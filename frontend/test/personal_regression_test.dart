import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:frontend/providers/calendar_provider.dart';
import 'package:frontend/organization/providers/organization_provider.dart';
import 'package:frontend/organization/services/repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Guest, sign in, personal CRUD and AI despite work errors, sign out',
    () async {
      SharedPreferences.setMockInitialValues({});
      int workCalls = 0, status = 404;
      bool allowed = false;
      final orgs = [
        {'id': 'a', 'name': 'A'},
        {'id': 'b', 'name': 'B'},
      ];
      final client = MockClient((req) async {
        final path = req.url.pathSegments.last;
        http.Response json(Object value, [int code = 200]) =>
            http.Response.bytes(
              utf8.encode(jsonEncode(value)),
              code,
              request: req,
              headers: {'content-type': 'application/json'},
            );
        if (path == 'signup' || path == 'token') {
          final guest = path == 'signup';
          return json({
            'access_token': 'test-session',
            'token_type': 'bearer',
            'refresh_token': 'local',
            'expires_in': 3600,
            'user': {
              'id': guest ? 'guest' : 'account',
              'email': 'account@example.test',
              'aud': 'authenticated',
              'created_at': '2026-01-01T00:00:00Z',
              'app_metadata': {},
              'user_metadata': {},
              'is_anonymous': guest,
            },
          });
        }
        if (path == 'logout') return http.Response('', 204, request: req);
        if (path == 'profiles') {
          return json([
            {'full_name': 'Test'},
          ]);
        }
        if (path == 'user_settings') {
          if (req.method == 'POST') {
            allowed = jsonDecode(req.body)['allow_ai'];
            return http.Response('', 201, request: req);
          }
          return json([
            {'allow_ai': allowed},
          ]);
        }
        if (path == 'categories') return json([]);
        if (path == 'delete_organization') {
          final data = jsonDecode(req.body);
          orgs.removeWhere(
            (o) => o['id'] == data['org'] && o['name'] == data['expected_name'],
          );
          return http.Response('', 204, request: req);
        }
        if ([
          'organization_members',
          'organization_resources',
          'calendar_templates',
          'organization_weeks',
        ].contains(path))
          return json([]);
        if (path == 'organizations') {
          if (status == 200) return json(orgs);
          workCalls++;
          if (status == 0) throw http.ClientException('Offline');
          return json({'message': 'Unavailable', 'code': 'test'}, status);
        }
        if (path == 'events') {
          if (req.method == 'GET') return json([]);
          if (req.method == 'DELETE')
            return http.Response('', 204, request: req);
          return json({
            'id': 'personal',
            ...jsonDecode(req.body) as Map<String, dynamic>,
          });
        }
        if (path == 'ai-chat') {
          final data = jsonDecode(req.body);
          expect(data['busy'], hasLength(1));
          expect(data.containsKey('org'), false);
          return json({
            'reply': 'OK',
            'suggestions': [
              {
                'title': 'A',
                'start': '2026-05-05T10:00',
                'end': '2026-05-05T11:00',
              },
            ],
          });
        }
        throw StateError(path);
      });
      await Supabase.initialize(
        url: 'http://localhost:54321',
        publishableKey: 'test',
        httpClient: client,
        authOptions: const FlutterAuthClientOptions(
          autoRefreshToken: false,
          detectSessionInUri: false,
        ),
      );
      addTearDown(() => Supabase.instance.dispose());
      final p = CalendarProvider();
      final work = OrganizationProvider(OrganizationRepository());
      await p.bootstrap();
      expect(p.isLoggedIn, false);
      await work.load();
      expect(workCalls, 0);
      await p.loginAccount(email: 'account@example.test', password: 'fixture');
      expect(p.isLoggedIn, true);
      expect(workCalls, 0);
      final start = DateTime.now(), end = start.add(const Duration(hours: 1));
      p.jumpToDate(start);
      await p.addNewEvent(
        title: 'First',
        startTime: start,
        endTime: end,
        category: '',
      );
      for (final code in [404, 403, 0]) {
        status = code;
        await work.load();
        expect(work.error, isNotNull);
        expect(work.events, isEmpty);
        expect(p.focusedDate, start);
        expect(p.filteredEvents.single.title, 'First');
      }
      expect(workCalls, greaterThanOrEqualTo(3));
      await p.editEvent(
        id: 'personal',
        title: 'Updated',
        startTime: start,
        endTime: end,
        category: '',
      );
      expect(p.filteredEvents.single.title, 'Updated');
      expect(p.allowAi, false);
      await p.sendUserChatMessage('Schedule');
      expect(p.chatMessages, hasLength(1));
      await p.saveAiPermission(true);
      expect(allowed, true);
      await p.sendUserChatMessage('Schedule');
      expect(p.chatMessages.last['text'], 'OK');
      expect(p.chatMessages.last['suggestions'], hasLength(1));
      status = 200;
      await work.load();
      expect(work.id, 'a');
      await work.deleteOrganization('a', 'A');
      expect(work.id, 'b');
      await work.deleteOrganization('b', 'B');
      expect(work.id, isNull);
      expect(work.orgs, isEmpty);
      expect(p.filteredEvents.single.title, 'Updated');
      await p.removeEvent('personal');
      expect(p.filteredEvents, isEmpty);
      await p.logoutToGuestMode();
      expect(p.isLoggedIn, false);
      expect(p.chatMessages, hasLength(1));
      work.dispose();
      p.dispose();
    },
  );
}
