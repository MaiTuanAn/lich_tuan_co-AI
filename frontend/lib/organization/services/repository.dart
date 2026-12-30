import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/calendar.dart';

class OrganizationRepository {
  SupabaseClient get db => Supabase.instance.client;
  Future<Rows> organizations() => db
      .from('organizations')
      .select()
      .eq('created_by', db.auth.currentUser!.id)
      .order('name');
  Future<Rows> list(String table, String org, {String select = '*'}) =>
      db.from(table).select(select).eq('organization_id', org);
  Future<Data?> week(String org, DateTime date) => db
      .from('organization_weeks')
      .select()
      .eq('organization_id', org)
      .eq('start_date', iso(date))
      .maybeSingle();
  Future<Rows> events(String id) async {
    final result = <Data>[];
    for (int i = 0; ; i += 500) {
      final page = await db
          .from('organization_events')
          .select()
          .eq('week_id', id)
          .order('sort_order')
          .range(i, i + 499);
      result.addAll(page.map(flatten));
      if (page.length < 500) return result;
    }
  }

  Future<void> deleteOrganization(String id, String name) async {
    await db.rpc(
      'delete_organization',
      params: {'org': id, 'expected_name': name},
    );
  }

  Future<dynamic> write(String? org, String op, Data data) => op == 'clear_week'
      ? db.rpc('clear_organization_week', params: {'org': org, 'p': data})
      : op == 'activity_schedule'
      ? db.rpc('org_activity_schedule', params: {'org': org, 'p': data})
      : op == 'template'
      ? db.rpc('org_template', params: {'org': org, 'p': data})
      : db.rpc('org_write', params: {'org': org, 'op': op, 'p': data});
  Future<Data> ask(String function, Data data) async =>
      Data.from((await db.functions.invoke(function, body: data)).data);
}
