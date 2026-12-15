import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/supabase_client.dart';
import 'family_repository.dart';

class FamilyPage extends StatefulWidget {
  const FamilyPage({super.key});

  @override
  State<FamilyPage> createState() => _FamilyPageState();
}

class _FamilyPageState extends State<FamilyPage> {
  final _repository = FamilyRepository();
  Family? _family;
  List<FamilyMember> _members = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final family = await _repository.getOrCreateMyFamily();
      final members = await _repository.getMembers(family.id);
      if (mounted) {
        setState(() {
          _family = family;
          _members = members;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<String?> _askForValue({
    required String title,
    required String label,
    required String action,
    TextCapitalization capitalization = TextCapitalization.none,
  }) async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: capitalization,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: Text(action),
          ),
        ],
      ),
    );
    controller.dispose();
    return value;
  }

  Future<void> _perform(Future<Family> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final family = await action();
      final members = await _repository.getMembers(family.id);
      if (mounted) {
        setState(() {
          _family = family;
          _members = members;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createFamily() async {
    if (!await _confirmFamilySwitch()) return;
    final name = await _askForValue(
      title: 'Создать семейный аккаунт',
      label: 'Название семьи',
      action: 'Создать',
    );
    if (name == null || name.isEmpty) return;
    await _perform(() => _repository.create(name));
  }

  Future<void> _joinFamily() async {
    if (!await _confirmFamilySwitch()) return;
    final code = await _askForValue(
      title: 'Присоединиться к семье',
      label: 'Код приглашения',
      action: 'Присоединиться',
      capitalization: TextCapitalization.characters,
    );
    if (code == null || code.isEmpty) return;
    await _perform(() => _repository.join(code));
  }

  Future<bool> _confirmFamilySwitch() async {
    if (_family == null) return true;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Сменить семейный аккаунт?'),
            content: const Text(
              'Вы выйдете из текущей семьи. Ваши продукты останутся в аккаунте, '
              'но перестанут быть видны её участникам.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Продолжить'),
              ),
            ],
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = supabase.auth.currentUser?.id;
    return Scaffold(
      appBar: AppBar(title: const Text('Семья')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  if (_error != null)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ),
                  if (_family != null) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _family!.name,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Все участники видят общие продукты и могут их редактировать.',
                            ),
                            const SizedBox(height: 18),
                            const Text('Код приглашения'),
                            Row(
                              children: [
                                Expanded(
                                  child: SelectableText(
                                    _family!.inviteCode,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(
                                          letterSpacing: 2,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Скопировать код',
                                  onPressed: () async {
                                    await Clipboard.setData(
                                      ClipboardData(text: _family!.inviteCode),
                                    );
                                    if (mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                            const SnackBar(
                                              content: Text('Код скопирован'),
                                            ),
                                          );
                                    }
                                  },
                                  icon: const Icon(Icons.copy),
                                ),
                              ],
                            ),
                            Text(
                              'Ваша роль: ${_family!.role == 'owner' ? 'владелец' : 'участник'}',
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Участники (${_members.length})',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    ..._members.map((member) {
                      final isMe = member.userId == currentUserId;
                      final suffix = member.userId.length > 8
                          ? member.userId.substring(0, 8)
                          : member.userId;
                      final displayName = member.displayName?.trim();
                      return ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.person_outline),
                        ),
                        title: Text(
                          isMe
                              ? 'Вы'
                              : displayName?.isNotEmpty == true
                              ? displayName!
                              : 'Участник $suffix',
                        ),
                        trailing: Text(
                          member.role == 'owner' ? 'Владелец' : 'Участник',
                        ),
                      );
                    }),
                  ],
                  const SizedBox(height: 14),
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : _joinFamily,
                    icon: const Icon(Icons.group_add_outlined),
                    label: const Text('Ввести код приглашения'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _createFamily,
                    icon: const Icon(Icons.add_home_outlined),
                    label: const Text('Создать новую семью'),
                  ),
                  if (_busy)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                ],
              ),
            ),
    );
  }
}
