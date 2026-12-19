import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/scope.dart';
import '../core/texts.dart';
import '../theme/skin.dart';
import '../widgets/common.dart';

/// Benutzer anlegen, Rechte und sichtbare Bibliotheken festlegen, löschen.
class UsersPage extends StatelessWidget {
  const UsersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final skin = context.skin;
    return Loader<(List<User>, List<Library>)>(
      load: () async =>
          await (context.repo.users(), context.repo.libraries()).wait,
      builder: (context, data, reload) {
        final (users, libraries) = data;
        Future<void> edit([User? user]) async {
          if (await showDialog<bool>(
                context: context,
                builder: (_) => _UserDialog(user: user, libraries: libraries),
              ) ==
              true) {
            reload();
          }
        }

        return Scaffold(
          appBar: AppBar(
            title: Text(l.users),
            actions: [
              IconButton(
                tooltip: l.addUser,
                icon: const Icon(Icons.person_add_alt),
                onPressed: edit,
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final u in users)
                ListTile(
                  leading: Icon(
                    u.isAdmin
                        ? Icons.admin_panel_settings_outlined
                        : Icons.person_outline,
                  ),
                  title: Text(u.displayName),
                  subtitle: Text(
                    [
                      u.username,
                      if (u.isAdmin) l.admin,
                      if (u.canUpload) l.canUpload,
                      if (u.canEdit) l.canEdit,
                      if (!u.isAdmin && !u.canChangePassword) l.passwordFixed,
                    ].join(' · '),
                    style: TextStyle(color: skin.muted),
                  ),
                  onTap: () => edit(u),
                  trailing: u.id == context.app.session.user!.id
                      ? null
                      : IconButton(
                          tooltip: l.delete,
                          icon: Icon(Icons.delete_outline, color: skin.muted),
                          onPressed: () async {
                            if (!await confirm(
                              context,
                              l.deleteUserConfirm(u.displayName),
                              action: l.delete,
                              danger: true,
                            ))
                              return;
                            if (context.mounted &&
                                await run(
                                  context,
                                  () => context.repo.deleteUser(u.id),
                                ))
                              reload();
                          },
                        ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _UserDialog extends StatefulWidget {
  const _UserDialog({required this.user, required this.libraries});

  final User? user;
  final List<Library> libraries;

  @override
  State<_UserDialog> createState() => _UserDialogState();
}

class _UserDialogState extends State<_UserDialog> {
  late final _username = TextEditingController(
    text: widget.user?.username ?? '',
  );
  late final _displayName = TextEditingController(
    text: widget.user?.displayName ?? '',
  );
  final _password = TextEditingController();
  late final _blocked = TextEditingController(
    text: widget.user?.blockedTags.join(', ') ?? '',
  );
  late bool _admin = widget.user?.isAdmin ?? false;
  late bool _upload = widget.user?.canUpload ?? false;
  late bool _edit = widget.user?.canEdit ?? false;
  late bool _changePassword = widget.user?.canChangePassword ?? true;
  late final Set<int> _libraries = {...?widget.user?.libraryIds};

  @override
  void dispose() {
    _username.dispose();
    _displayName.dispose();
    _password.dispose();
    _blocked.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final repo = context.repo;
    final fields = {
      'display_name': _displayName.text.trim().isEmpty
          ? _username.text.trim()
          : _displayName.text.trim(),
      'is_admin': _admin,
      'can_upload': _upload,
      'can_edit': _edit,
      'can_change_password': _changePassword,
      'library_ids': _libraries.toList(),
      'blocked_tags': [
        for (final t in _blocked.text.split(','))
          if (t.trim().isNotEmpty) t.trim(),
      ],
      if (_password.text.isNotEmpty) 'password': _password.text,
    };
    final user = widget.user;
    final ok = await run(
      context,
      () => user == null
          ? repo.createUser({...fields, 'username': _username.text.trim()})
          : repo.updateUser(user.id, fields),
    );
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    final isNew = widget.user == null;
    return AlertDialog(
      title: Text(isNew ? l.addUser : widget.user!.displayName),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _username,
                enabled: isNew,
                decoration: InputDecoration(labelText: l.username),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _displayName,
                decoration: InputDecoration(labelText: l.displayName),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: isNew ? l.password : l.newPassword,
                  helperText: isNew ? null : l.passwordKeepHint,
                ),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _admin,
                onChanged: (v) => setState(() => _admin = v),
                title: Text(l.isAdmin),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _upload,
                onChanged: (v) => setState(() => _upload = v),
                title: Text(l.canUpload),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _edit,
                onChanged: (v) => setState(() => _edit = v),
                title: Text(l.canEdit),
              ),
              if (!_admin) ...[
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _changePassword,
                  onChanged: (v) => setState(() => _changePassword = v),
                  title: Text(l.canChangePassword),
                  subtitle: Text(l.canChangePasswordHint),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _blocked,
                  decoration: InputDecoration(
                    labelText: l.blockedTags,
                    helperText: l.blockedTagsHint,
                    helperMaxLines: 3,
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l.libraryAccess,
                    style: TextStyle(color: context.skin.muted),
                  ),
                ),
                for (final lib in widget.libraries)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _libraries.contains(lib.id),
                    title: Text(lib.name),
                    onChanged: (v) => setState(
                      () => v == true
                          ? _libraries.add(lib.id)
                          : _libraries.remove(lib.id),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l.cancel),
        ),
        FilledButton(onPressed: _save, child: Text(l.save)),
      ],
    );
  }
}
