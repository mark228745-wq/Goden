import '../../core/supabase_client.dart';

class Family {
  const Family({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.role,
  });

  final String id;
  final String name;
  final String inviteCode;
  final String role;

  factory Family.fromMap(Map<String, dynamic> map) => Family(
    id: map['family_id'] as String,
    name: map['family_name'] as String,
    inviteCode: map['invite_code'] as String,
    role: map['my_role'] as String,
  );
}

class FamilyMember {
  const FamilyMember({
    required this.userId,
    required this.role,
    this.displayName,
  });

  final String userId;
  final String role;
  final String? displayName;
}

class FamilyRepository {
  Future<Family> getOrCreateMyFamily() async {
    final result = await supabase.rpc('get_or_create_my_family');
    final rows = result as List<dynamic>;
    if (rows.isEmpty)
      throw StateError('Не удалось загрузить семейный аккаунт.');
    return Family.fromMap(rows.first as Map<String, dynamic>);
  }

  Future<Family> create(String name) async {
    final result = await supabase.rpc(
      'create_my_family',
      params: {'p_name': name.trim()},
    );
    final rows = result as List<dynamic>;
    if (rows.isEmpty) throw StateError('Не удалось создать семью.');
    return Family.fromMap(rows.first as Map<String, dynamic>);
  }

  Future<Family> join(String inviteCode) async {
    final result = await supabase.rpc(
      'join_family',
      params: {'p_invite_code': inviteCode.trim()},
    );
    final rows = result as List<dynamic>;
    if (rows.isEmpty) throw StateError('Не удалось присоединиться к семье.');
    return Family.fromMap(rows.first as Map<String, dynamic>);
  }

  Future<List<FamilyMember>> getMembers(String familyId) async {
    final rows = await supabase
        .from('family_members')
        .select('user_id, role')
        .eq('family_id', familyId)
        .order('joined_at');
    final members = (rows as List)
        .map(
          (row) => FamilyMember(
            userId: row['user_id'] as String,
            role: row['role'] as String,
          ),
        )
        .toList();
    if (members.isEmpty) return members;

    final profiles = await supabase
        .from('profiles')
        .select('id, display_name')
        .inFilter('id', members.map((member) => member.userId).toList());
    final nameByUserId = <String, String?>{};
    for (final profile in profiles) {
      nameByUserId[profile['id'] as String] =
          profile['display_name'] as String?;
    }

    return members
        .map(
          (member) => FamilyMember(
            userId: member.userId,
            role: member.role,
            displayName: nameByUserId[member.userId],
          ),
        )
        .toList();
  }
}
