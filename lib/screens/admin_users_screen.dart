// Manage Users screen (boss only), ported from the web auth branch
// (AliZok/Memorize, branch `auth`: src/views/AdminUsersView.vue).
// Lists every profile with its role; the boss can change roles.
// Role changes are enforced server-side by RLS (only boss).
import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../theme/app_colors.dart';

class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  List<Map<String, dynamic>> _profiles = [];
  bool _loading = true;
  String? _error;

  static const _roleLabels = {
    'boss': 'Boss',
    'admin': 'Admin',
    'client': 'Client',
  };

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
      final profiles = await AuthService.listProfiles();
      if (!mounted) return;
      setState(() => _profiles = profiles);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error =
          'Could not load users. Only the boss can see this page.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _changeRole(Map<String, dynamic> profile, String role) async {
    final previous = profile['role'] as String?;
    setState(() => profile['role'] = role);
    try {
      await AuthService.setUserRole(profile['id'] as String, role);
    } catch (_) {
      setState(() => profile['role'] = previous);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Role change failed. Only the boss can change roles.'),
        ),
      );
    }
  }

  String _dateLabel(String? createdAt) {
    if (createdAt == null) return '';
    final d = DateTime.tryParse(createdAt);
    if (d == null) return '';
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.secondary,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.navy),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Manage Users',
          style: TextStyle(
            color: AppColors.navy,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.navy),
            )
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.navy,
                        fontSize: 16,
                      ),
                    ),
                  ),
                )
              : _profiles.isEmpty
                  ? const Center(
                      child: Text(
                        'No users have registered yet.',
                        style: TextStyle(
                          color: AppColors.navy,
                          fontSize: 16,
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: _profiles.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final p = _profiles[index];
                        final role = (p['role'] as String?) ?? 'client';
                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (p['email'] as String?) ??
                                          (p['id'] as String)
                                              .substring(0, 8),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.navy,
                                      ),
                                    ),
                                    Text(
                                      _dateLabel(p['created_at'] as String?),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Color(0xFF5C6B8A),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: 130,
                                child: DropdownButtonFormField<String>(
                                  initialValue: _roleLabels.containsKey(role)
                                      ? role
                                      : 'client',
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 8),
                                    border: OutlineInputBorder(),
                                  ),
                                  items: _roleLabels.entries
                                      .map((e) => DropdownMenuItem(
                                            value: e.key,
                                            child: Text(e.value),
                                          ))
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null && v != role) {
                                      _changeRole(p, v);
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
    );
  }
}
