import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/calendar.dart';
import '../services/repository.dart';

class CalendarMode extends ChangeNotifier {
  bool active = false;
  void switchMode() {
    FocusManager.instance.primaryFocus?.unfocus();
    active = !active;
    notifyListeners();
  }
}

class OrganizationProvider extends ChangeNotifier {
  final OrganizationRepository repo;
  OrganizationProvider(this.repo);
  StreamSubscription<AuthState>? _subscription;
  int epoch = 0;
  GlobalKey<NavigatorState> navigation = GlobalKey<NavigatorState>();
  String? user, error;
  bool grid = true;
  bool busy = false, chat = false, saving = false;
  DateTime start = monday(today());
  final _lastWeekByOrg = <String, DateTime>{};
  Rows orgs = [], events = [];
  Data? org, week;
  List<Template> templates = [];
  Directory directory = Directory([], []);
  Template? template;
  String query = '', filter = '';
  Rows messages = [];
  void toggleChat() {
    if (template == null) return;
    chat = !chat;
    update();
  }

  String? get id => org?['id'];
  Data get target => {'start_date': iso(start), 'template_id': template?.id};
  void watch() {
    _subscription = repo.db.auth.onAuthStateChange.listen((s) {
      if (s.session?.user.id != user) load();
    });
    load();
  }

  void update() {
    notifyListeners();
  }

  @override
  void dispose() {
    epoch++;
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> load({String? select, DateTime? date}) async {
    final token = ++epoch;
    navigation = GlobalKey<NavigatorState>();
    final u = repo.db.auth.currentUser;
    final wanted = user == u?.id ? select ?? id : null;
    if (user != u?.id) _lastWeekByOrg.clear();
    if (wanted != id || user != u?.id) {
      chat = false;
    }
    user = u?.id;
    org = null;
    week = null;
    template = null;
    templates = [];
    orgs = [];
    events = [];
    messages = [];
    directory = Directory([], []);
    query = filter = '';
    error = null;
    busy = true;
    notifyListeners();
    try {
      if (u == null || u.isAnonymous) {
        error = l(
          'Hãy đăng nhập bằng tài khoản đã đăng ký.',
          'Sign in with a registered account.',
        );
        return;
      }
      final all = await repo.organizations();
      if (token != epoch) return;
      orgs = all;
      if (all.isEmpty) return;
      final chosen =
          all.where((o) => o['id'] == wanted).firstOrNull ?? all.first;
      final String oid = chosen['id'];
      final selectedWeek = date ?? _lastWeekByOrg[oid] ?? monday(today());
      final members = await repo.list('organization_members', oid);

      final resources = await repo.list('organization_resources', oid);
      final ts = (await repo.list(
        'calendar_templates',
        oid,
        select: '*,template_fields(*)',
      )).map(Template.from).toList();
      final w = await repo.week(oid, selectedWeek);
      final rows = w == null ? <Data>[] : await repo.events(w['id']);
      if (token != epoch) return;
      start = selectedWeek;
      _lastWeekByOrg[oid] = selectedWeek;
      messages = [
        {
          'isUser': false,
          'text': l(
            'Gửi danh sách hoạt động, thời lượng, số người và phòng để xếp lịch.',
            'Send activities, durations, attendance and rooms to plan your week.',
          ),
        },
      ];
      org = chosen;
      // Keep all versions available for weeks already bound to a template.
      templates = currentTemplates(ts);
      directory = Directory(members, resources);
      week = w;
      events = rows;
      template = w == null
          ? currentTemplates(ts.where((t) => t.data['status'] != 'draft'))
                .firstOrNull
          : ts.firstWhere((t) => t.id == w['template_id']);
    } catch (e) {
      if (token == epoch) {
        error = l(
          'Không tải được lịch cơ quan.',
          'Cannot load organization calendar.',
        );
      }
    } finally {
      if (token == epoch) {
        busy = false;
        notifyListeners();
      }
    }
  }

  Future<void> deleteOrganization(String orgId, String name) async {
    if (busy || saving || id != orgId)
      throw StateError('Organization unavailable');
    final token = epoch;
    saving = true;
    try {
      await repo.deleteOrganization(orgId, name);
      if (token != epoch) return;
      _lastWeekByOrg.remove(orgId);
      chat = false;
      await load(
        select: orgs.where((o) => o['id'] != orgId).firstOrNull?['id'],
      );
    } finally {
      saving = false;
    }
  }

  Future<dynamic> write(String op, Data data) async {
    if (saving) throw StateError('Busy');
    final token = epoch;
    saving = true;
    try {
      final result = await repo.write(id, op, data);
      if (token == epoch) await load(select: op == 'create' ? result : null);
      return result;
    } on PostgrestException catch (e) {
      if (token == epoch && e.message == 'Forbidden') await load();
      rethrow;
    } finally {
      saving = false;
    }
  }

  Future<Data?> ask(String function, Data data) async {
    final token = epoch;
    try {
      final result = await repo.ask(function, {'org': id, ...target, ...data});
      return token == epoch ? result : null;
    } on FunctionException catch (e) {
      if (token == epoch && [401, 403].contains(e.status)) await load();
      rethrow;
    }
  }

  Rows get filtered {
    final fs = template!.visible;
    final result = events
        .where(
          (e) => fs.any(
            (f) =>
                (filter.isEmpty || filter == f.key) &&
                norm(directory.display(f, e)).contains(norm(query)),
          ),
        )
        .toList();
    return result;
  }
}
