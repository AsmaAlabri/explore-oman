import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'ui_helpers.dart';
import 'user_roles.dart';

final usersRef = FirebaseDatabase.instance.ref('users');

/// Admin screen: every registered account, with its role and —
/// for Local Business Owner accounts — whether the admin has
/// approved them yet. A business owner can't add/manage a business
/// (see my_business.dart) until their account is approved here.
class ManageUsersPage extends StatefulWidget {
  const ManageUsersPage({super.key});

  @override
  State<ManageUsersPage> createState() => _ManageUsersPageState();
}

class _ManageUsersPageState extends State<ManageUsersPage> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  bool _pendingOnly = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _setApproved(String uid, bool approved) {
    return usersRef.child(uid).update({
      'approved': approved,
      'rejected': false,
    });
  }

  Future<void> _reject(String uid) {
    return usersRef.child(uid).update({'approved': false, 'rejected': true});
  }

  Future<void> _approveWithConfirm(_UserRow user) async {
    final ok = await confirmAction(
      context,
      title: 'Approve this business owner?',
      message:
          'Confirm that you checked the permit details of ${user.name}. They will be able to add their business.',
      confirmLabel: 'Approve',
    );
    if (ok) await _setApproved(user.uid, true);
  }

  Future<void> _rejectWithConfirm(_UserRow user) async {
    final ok = await confirmAction(
      context,
      title: 'Reject this business owner?',
      message: '${user.name} will not be able to add a business.',
      confirmLabel: 'Reject',
      danger: true,
    );
    if (ok) await _reject(user.uid);
  }

  Future<void> _revokeWithConfirm(_UserRow user) async {
    final ok = await confirmAction(
      context,
      title: 'Revoke approval?',
      message: '${user.name} will lose access to add or manage a business.',
      confirmLabel: 'Revoke',
      danger: true,
    );
    if (ok) await _reject(user.uid);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF3F1EE),
      appBar: AppBar(
        backgroundColor: Colors.brown[900],
        title: const Text('Manage Users'),
        centerTitle: true,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: TextField(
              controller: _searchController,
              style: const TextStyle(color: Color(0xFF212121), fontSize: 16),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
              decoration: InputDecoration(
                hintText: 'Search by name, email or role',
                hintStyle: const TextStyle(color: Color(0xFF616161)),
                prefixIcon: const Icon(Icons.search, color: Colors.brown),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear, color: Colors.brown),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.brown.shade200),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilterChip(
                label: const Text('Waiting for approval only'),
                selected: _pendingOnly,
                selectedColor: Colors.orange.shade100,
                onSelected: (v) => setState(() => _pendingOnly = v),
              ),
            ),
          ),
          Expanded(child: _buildList()),
        ],
      ),
    );
  }

  Widget _buildList() {
    return StreamBuilder(
        stream: usersRef.onValue,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final value = snapshot.data?.snapshot.value;
          final users = <_UserRow>[];

          if (value is Map) {
            for (final entry in value.entries) {
              if (entry.value is Map) {
                final data = entry.value as Map;
                users.add(
                  _UserRow(
                    uid: entry.key.toString(),
                    name: (data['name'] ?? '').toString(),
                    email: (data['email'] ?? '').toString(),
                    role: (data['role'] ?? defaultUserRole).toString(),
                    approved: data['approved'] == true,
                    rejected: data['rejected'] == true,
                    permit: data['businessPermit'] is Map
                        ? Map<String, dynamic>.from(data['businessPermit'] as Map)
                        : null,
                  ),
                );
              }
            }
          }

          users.removeWhere((u) {
            if (_pendingOnly &&
                !(u.role == 'business_owner' && !u.approved && !u.rejected)) {
              return true;
            }
            if (_query.isEmpty) return false;
            return !(u.name.toLowerCase().contains(_query) ||
                u.email.toLowerCase().contains(_query) ||
                roleLabel(u.role).toLowerCase().contains(_query));
          });

          if (users.isEmpty) {
            return const Center(child: Text('No users found.'));
          }

          // Business owners waiting on approval first, then everyone
          // else alphabetically by name.
          users.sort((a, b) {
            final aPending = a.role == 'business_owner' && !a.approved;
            final bPending = b.role == 'business_owner' && !b.approved;
            if (aPending != bPending) return aPending ? -1 : 1;
            return a.name.toLowerCase().compareTo(b.name.toLowerCase());
          });

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            itemCount: users.length,
            itemBuilder: (context, index) {
              final user = users[index];
              return _UserCard(
                user: user,
                onApprove: () => _approveWithConfirm(user),
                onReject: () => _rejectWithConfirm(user),
                onRevoke: () => _revokeWithConfirm(user),
              );
            },
          );
        },
    );
  }
}

class _UserRow {
  const _UserRow({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    required this.approved,
    this.rejected = false,
    this.permit,
  });

  final String uid;
  final String name;
  final String email;
  final String role;
  final bool approved;
  final bool rejected;
  final Map<String, dynamic>? permit;
}

Color _roleColor(String role) {
  switch (role) {
    case 'admin':
      return Colors.brown[900]!;
    case 'business_owner':
      return Colors.brown[500]!;
    default:
      return Colors.brown[300]!;
  }
}

class _UserCard extends StatelessWidget {
  const _UserCard({
    required this.user,
    required this.onApprove,
    required this.onReject,
    required this.onRevoke,
  });

  final _UserRow user;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final isBusinessOwner = user.role == 'business_owner';
    final initial =
        user.name.isNotEmpty ? user.name[0].toUpperCase() : '?';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: Colors.brown[100],
                child: Text(
                  initial,
                  style: TextStyle(
                    color: Colors.brown[800],
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.name.isEmpty ? '(no name)' : user.name,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(
                      user.email,
                      style: const TextStyle(
                        color: Color(0xFF424242),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _roleColor(user.role).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  roleLabel(user.role),
                  style: TextStyle(
                    color: _roleColor(user.role),
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          if (isBusinessOwner) ...[
            const SizedBox(height: 10),
            if (user.permit != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: Colors.brown.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Business permit details',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF3E2723),
                      ),
                    ),
                    const SizedBox(height: 4),
                    for (final line in [
                      'Business: ${user.permit!['businessName'] ?? '-'}',
                      'Permit no.: ${user.permit!['permitNumber'] ?? '-'}',
                      'Issued by: ${user.permit!['issuingAuthority'] ?? '-'}',
                      'Expires: ${user.permit!['expiry'] ?? '-'}',
                    ])
                      Text(
                        line,
                        style: const TextStyle(
                          color: Color(0xFF212121),
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
              ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: (user.approved
                            ? Colors.green
                            : (user.rejected ? Colors.red : Colors.orange))
                        .withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    user.approved
                        ? 'Approved'
                        : (user.rejected ? 'Rejected' : 'Waiting for approval'),
                    style: TextStyle(
                      color: user.approved
                          ? Colors.green.shade800
                          : (user.rejected
                              ? Colors.red.shade800
                              : Colors.orange.shade900),
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                  ),
                ),
                const Spacer(),
                if (user.approved)
                  OutlinedButton.icon(
                    onPressed: onRevoke,
                    icon: const Icon(Icons.block, size: 16, color: Colors.red),
                    label: const Text(
                      'Revoke',
                      style: TextStyle(color: Colors.red),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.red),
                    ),
                  )
                else ...[
                  if (!user.rejected)
                    OutlinedButton.icon(
                      onPressed: onReject,
                      icon: const Icon(Icons.close, size: 16, color: Colors.red),
                      label: const Text(
                        'Reject',
                        style: TextStyle(color: Colors.red),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.red),
                      ),
                    ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: onApprove,
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Approve'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}