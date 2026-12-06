import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../controllers/chat_controller.dart';
import '../services/user_lookup.dart';
import '../theme/app_theme.dart';
import '../widgets/engaging_ui.dart';
import 'chat_screen.dart';

class ChatRoomsScreen extends StatefulWidget {
  final int? initialRoomId;
  final String? initialTitle;

  const ChatRoomsScreen({
    super.key,
    this.initialRoomId,
    this.initialTitle,
  });

  @override
  State<ChatRoomsScreen> createState() => _ChatRoomsScreenState();
}

class _ChatRoomsScreenState extends State<ChatRoomsScreen> {
  final _supabase = Supabase.instance.client;
  final TextEditingController _msgCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  List<Map<String, dynamic>> _enrichedRooms = [];
  bool isLoading = true;
  int? currentUserId;
  String currentUserRole = 'vendor';
  String _search = '';
  int? _selectedRoomId;
  String _selectedTitle = '';
  ChatController? _embeddedChatCtrl;
  Worker? _msgWorker;

  @override
  void initState() {
    super.initState();
    _fetchRooms();
  }

  @override
  void dispose() {
    _msgWorker?.dispose();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchRooms() async {
    if (mounted) setState(() => isLoading = true);
    try {
      final email = _supabase.auth.currentUser?.email;
      if (email == null) {
        if (mounted) setState(() => isLoading = false);
        return;
      }

      final userRes = await UserLookup.byEmail(email, columns: 'id, role');
      if (userRes == null) {
        if (mounted) setState(() => isLoading = false);
        return;
      }
      currentUserId = userRes['id'];
      currentUserRole = (userRes['role'] ?? 'vendor').toString();

      final directRooms = await _supabase
          .from('chat_rooms')
          .select('id, user1_id, user2_id')
          .or('user1_id.eq.$currentUserId,user2_id.eq.$currentUserId') as List;

      final participantRooms = await _supabase
          .from('chat_participants')
          .select('room_id')
          .eq('user_id', currentUserId!) as List;

      final Set<dynamic> allRoomIds = {
        ...directRooms.map((r) => r['id']),
        ...participantRooms.map((p) => p['room_id']),
        ?widget.initialRoomId,
      };

      if (allRoomIds.isEmpty) {
        if (mounted) {
          setState(() {
            _enrichedRooms = <Map<String, dynamic>>[];
            isLoading = false;
          });
        }
        return;
      }

      final List<Map<String, dynamic>> enriched = [];
      for (final roomId in allRoomIds) {
        int? otherId;
        final directRoom = directRooms
            .cast<Map<String, dynamic>>()
            .where((r) => r['id'] == roomId)
            .firstOrNull;
        if (directRoom != null) {
          final u1 = directRoom['user1_id'] as int?;
          final u2 = directRoom['user2_id'] as int?;
          otherId = (u1 != currentUserId) ? u1 : u2;
        } else {
          final roomRow = await _supabase
              .from('chat_rooms')
              .select('user1_id, user2_id')
              .eq('id', roomId)
              .maybeSingle();
          if (roomRow != null) {
            final u1 = roomRow['user1_id'] as int?;
            final u2 = roomRow['user2_id'] as int?;
            otherId = (u1 != currentUserId) ? u1 : u2;
          }
        }

        if (otherId == null) {
          final parts = await _supabase
              .from('chat_participants')
              .select('user_id')
              .eq('room_id', roomId) as List;
          otherId = parts
              .map((p) => p['user_id'] as int?)
              .firstWhere((id) => id != currentUserId, orElse: () => null);
        }

        String otherName = (roomId == widget.initialRoomId && (widget.initialTitle ?? '').isNotEmpty)
            ? widget.initialTitle!
            : 'Unknown';
        String otherRole = 'User';
        String otherEmail = '';
        if (otherId != null) {
          final otherUser = await _supabase
              .from('users')
              .select('name, role, email, store_name')
              .eq('id', otherId)
              .maybeSingle();
          final storeName = (otherUser?['store_name'] ?? '').toString().trim();
          final rawName = (otherUser?['name'] ?? 'User').toString().trim();
          otherName = storeName.isNotEmpty && storeName.toLowerCase() != rawName.toLowerCase()
              ? '$storeName ($rawName)'
              : (storeName.isNotEmpty ? storeName : rawName);
          otherRole = otherUser?['role']?.toString() ?? 'User';
          otherEmail = otherUser?['email']?.toString() ?? '';
        }

        final msgs = await _supabase
            .from('chat_messages')
            .select('message, created_at')
            .eq('room_id', roomId)
            .order('created_at', ascending: false)
            .limit(1) as List;

        enriched.add({
          'room_id': roomId,
          'other_name': otherName,
          'other_role': otherRole,
          'other_email': otherEmail,
          'last_message': msgs.isNotEmpty ? (msgs.first['message'] ?? '') : 'No messages yet',
          'last_time': msgs.isNotEmpty ? (msgs.first['created_at'] ?? '') : '',
        });
      }

      if (mounted) {
        setState(() {
          _enrichedRooms = enriched;
          isLoading = false;
          if (widget.initialRoomId != null && _selectedRoomId == null) {
            final match = enriched.where((r) => r['room_id'] == widget.initialRoomId).firstOrNull;
            final title = match?['other_name']?.toString() ?? widget.initialTitle ?? 'Chat';
            _openEmbedded(widget.initialRoomId!, title);
          } else if (_selectedRoomId == null && enriched.isNotEmpty) {
            _openEmbedded(enriched.first['room_id'] as int, enriched.first['other_name'] as String);
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _enrichedRooms = <Map<String, dynamic>>[];
          isLoading = false;
        });
      }
    }
  }

  void _openEmbedded(int roomId, String title) {
    if (_embeddedChatCtrl == null) {
      _embeddedChatCtrl = Get.put(ChatController(), tag: 'inbox_embedded');
      _msgWorker = ever(_embeddedChatCtrl!.messages, (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scrollCtrl.hasClients) {
            _scrollCtrl.animateTo(
              _scrollCtrl.position.maxScrollExtent,
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOut,
            );
          }
        });
      });
    }
    _selectedRoomId = roomId;
    _selectedTitle = title;
    _embeddedChatCtrl!.joinRoom(roomId);
  }

  Future<void> _startNewAdminChat() async {
    if (currentUserId == null) return;
    try {
      final rows = await _supabase
          .from('users')
          .select('id, name, role, email, store_name')
          .neq('role', 'admin')
          .order('name', ascending: true) as List;

      String q = '';
      final picked = await Get.dialog<Map<String, dynamic>>(
        StatefulBuilder(
          builder: (ctx, setS) {
            final list = rows.cast<Map<String, dynamic>>().where((u) {
              if (q.isEmpty) return true;
              final hay = '${u['name']} ${u['role']} ${u['email']} ${u['store_name']}'.toLowerCase();
              return hay.contains(q);
            }).toList();

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
              title: const Text('Start New Conversation', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              content: SizedBox(
                width: 390,
                height: 380,
                child: Column(
                  children: [
                    TextField(
                      onChanged: (v) => setS(() => q = v.trim().toLowerCase()),
                      decoration: const InputDecoration(
                        hintText: 'Search customer, vendor or rider...',
                        prefixIcon: Icon(Icons.search_rounded, size: 19),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: ListView.builder(
                        itemCount: list.length,
                        itemBuilder: (_, i) {
                          final u = list[i];
                          final store = (u['store_name'] ?? '').toString().trim();
                          final name = (u['name'] ?? 'User').toString().trim();
                          final title = store.isNotEmpty && store != name ? '$store ($name)' : name;
                          return ListTile(
                            leading: EngagingIconBadge(
                              icon: u['role'] == 'vendor'
                                  ? Icons.storefront_rounded
                                  : (u['role'] == 'rider' ? Icons.two_wheeler_rounded : Icons.person_rounded),
                              color: AppColors.primary,
                              size: 36,
                              iconSize: 17,
                              circle: true,
                            ),
                            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                            subtitle: Text('${u['role']}'.toUpperCase(), style: const TextStyle(fontSize: 10.5)),
                            onTap: () => Get.back(result: u),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Get.back(), child: const Text('Cancel')),
              ],
            );
          },
        ),
      );
      if (picked == null) return;

      final targetId = picked['id'] as int;
      final existing = await _supabase
          .from('chat_rooms')
          .select('id')
          .or('and(user1_id.eq.$currentUserId,user2_id.eq.$targetId),and(user1_id.eq.$targetId,user2_id.eq.$currentUserId)')
          .limit(1) as List;

      int roomId;
      if (existing.isNotEmpty) {
        roomId = existing.first['id'] as int;
      } else {
        final created = await _supabase
            .from('chat_rooms')
            .insert({'user1_id': currentUserId, 'user2_id': targetId})
            .select('id')
            .single();
        roomId = created['id'] as int;
        try {
          await _supabase.from('chat_participants').insert([
            {'room_id': roomId, 'user_id': currentUserId},
            {'room_id': roomId, 'user_id': targetId},
          ]);
        } catch (_) {}
      }

      final title = (picked['store_name'] ?? '').toString().trim().isNotEmpty
          ? '${picked['store_name']} (${picked['name']})'
          : (picked['name'] ?? 'User').toString();

      await _fetchRooms();
      if (!mounted) return;
      if (MediaQuery.sizeOf(context).width >= 900) {
        setState(() => _openEmbedded(roomId, title));
      } else {
        await Get.to(() => ChatScreen(roomId: roomId, title: title));
        _fetchRooms();
      }
    } catch (e) {
      Get.snackbar('Error', 'Could not start chat: $e');
    }
  }

  Future<void> _startDisputeWithAdmin() async {
    if (currentUserId == null) return;

    final adminRes = await _supabase
        .from('users')
        .select('id')
        .eq('role', 'admin')
        .maybeSingle();
    if (adminRes == null) {
      Get.snackbar('Error', 'No admin found.');
      return;
    }
    final adminId = adminRes['id'];

    final room = await _supabase.from('chat_rooms').insert({
      'user1_id': currentUserId,
      'user2_id': adminId,
    }).select('id').single();

    try {
      await _supabase.from('chat_participants').insert([
        {'room_id': room['id'], 'user_id': currentUserId},
        {'room_id': room['id'], 'user_id': adminId},
      ]);
    } catch (_) {}

    if (!mounted) return;
    if (MediaQuery.sizeOf(context).width >= 900) {
      await _fetchRooms();
      if (!mounted) return;
      setState(() => _openEmbedded(room['id'] as int, 'Dispute with Admin'));
    } else {
      await Get.to(() => ChatScreen(roomId: room['id'], title: 'Dispute with Admin'));
      _fetchRooms();
    }
  }

  String _formatTime(String isoString) {
    if (isoString.isEmpty) return '';
    try {
      final dt = DateTime.parse(isoString).toLocal();
      final now = DateTime.now();
      final diff = now.difference(dt);
      if (diff.inMinutes < 1) return 'Just now';
      if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
      if (diff.inHours < 24) return '${diff.inHours}h ago';
      return '${diff.inDays}d ago';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;

    final filtered = _enrichedRooms.where((r) {
      if (_search.isEmpty) return true;
      return (r['other_name'] as String).toLowerCase().contains(_search) ||
          (r['last_message'] as String).toLowerCase().contains(_search) ||
          (r['other_role'] as String).toLowerCase().contains(_search);
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.bgLight,
      appBar: AppBar(
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Messages & Support Inbox',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17.5),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _fetchRooms,
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : wide
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      SizedBox(width: 320, child: _roomsPane(filtered, wide: true)),
                      const SizedBox(width: 14),
                      Expanded(flex: 6, child: _conversationPane()),
                      const SizedBox(width: 14),
                      SizedBox(width: 270, child: _participantInfoPane()),
                    ],
                  ),
                )
              : _roomsPane(filtered, wide: false),
    );
  }

  Widget _roomsPane(List<Map<String, dynamic>> rooms, {required bool wide}) {
    final isAdmin = currentUserRole == 'admin';

    return PortalSurfaceCard(
      padding: const EdgeInsets.all(16),
      radius: 22,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const EngagingIconBadge(
                icon: Icons.chat_bubble_rounded,
                color: AppColors.primary,
                size: 38,
                iconSize: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Chats', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    Text(
                      '${rooms.length} conversation(s)',
                      style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
            decoration: const InputDecoration(
              hintText: 'Search chats...',
              prefixIcon: Icon(Icons.search_rounded, size: 20),
              contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: isAdmin ? AppColors.primary : AppColors.accent,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 42),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              icon: Icon(isAdmin ? Icons.add_comment_rounded : Icons.gavel_rounded, size: 17),
              label: Text(
                isAdmin ? 'Start New Chat' : 'Open Dispute with Admin',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
              ),
              onPressed: isAdmin ? _startNewAdminChat : _startDisputeWithAdmin,
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: rooms.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        EngagingIconBadge(
                          icon: Icons.chat_bubble_outline_rounded,
                          color: AppColors.primary,
                          size: 62,
                          iconSize: 28,
                          circle: true,
                        ),
                        SizedBox(height: 12),
                        Text('No active chats.', style: TextStyle(color: AppColors.textSecondary)),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: rooms.length,
                    itemBuilder: (context, index) {
                      final room = rooms[index];
                      final id = room['room_id'] as int;
                      final name = room['other_name'] as String;
                      final role = (room['other_role'] ?? 'user').toString();
                      final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
                      final isSel = wide && _selectedRoomId == id;

                      return GestureDetector(
                        onTap: () {
                          if (wide) {
                            setState(() => _openEmbedded(id, name));
                          } else {
                            Get.to(() => ChatScreen(roomId: id, title: name));
                          }
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isSel ? AppColors.primarySurface : AppColors.bgLight,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isSel ? AppColors.primary.withValues(alpha: 0.35) : AppColors.cardBorder,
                            ),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 21,
                                backgroundColor: AppColors.primary.withValues(alpha: 0.14),
                                child: Text(
                                  initial,
                                  style: const TextStyle(
                                    color: AppColors.primaryDark,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          role.toUpperCase(),
                                          style: const TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      room['last_message'],
                                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _formatTime(room['last_time']),
                                style: const TextStyle(color: AppColors.textHint, fontSize: 10.5),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _conversationPane() {
    if (_selectedRoomId == null || _embeddedChatCtrl == null) {
      return const PortalSurfaceCard(
        child: Center(
          child: Text('Select a conversation to view messages', style: TextStyle(color: AppColors.textSecondary)),
        ),
      );
    }

    return PortalSurfaceCard(
      padding: EdgeInsets.zero,
      radius: 22,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.divider)),
            ),
            child: Row(
              children: [
                const EngagingIconBadge(
                  icon: Icons.person_rounded,
                  color: AppColors.primary,
                  size: 40,
                  iconSize: 19,
                  circle: true,
                  showPulseDot: true,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _selectedTitle,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
                  ),
                ),
                const StatusPillBadge(label: 'Live', color: AppColors.success),
              ],
            ),
          ),
          Expanded(
            child: Obx(() {
              if (_embeddedChatCtrl!.isLoading.value) {
                return const Center(child: CircularProgressIndicator(color: AppColors.primary));
              }
              if (_embeddedChatCtrl!.messages.isEmpty) {
                return const Center(
                  child: Text('No messages yet. Say hi!', style: TextStyle(color: AppColors.textSecondary)),
                );
              }
              return ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.all(18),
                itemCount: _embeddedChatCtrl!.messages.length,
                itemBuilder: (_, index) {
                  final msg = _embeddedChatCtrl!.messages[index];
                  final isMe = msg.senderId == _embeddedChatCtrl!.currentUserBigintId;
                  return Align(
                    alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                      constraints: const BoxConstraints(maxWidth: 420),
                      decoration: BoxDecoration(
                        color: isMe ? AppColors.primaryDark : AppColors.bgLight,
                        borderRadius: BorderRadius.only(
                          topLeft: const Radius.circular(18),
                          topRight: const Radius.circular(18),
                          bottomLeft: Radius.circular(isMe ? 18 : 4),
                          bottomRight: Radius.circular(isMe ? 4 : 18),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                        children: [
                          Text(
                            msg.message,
                            style: TextStyle(
                              color: isMe ? Colors.white : AppColors.textPrimary,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            DateFormat('hh:mm a').format(msg.createdAt.toLocal()),
                            style: TextStyle(
                              color: isMe ? Colors.white60 : AppColors.textHint,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            }),
          ),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.divider)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _msgCtrl,
                    decoration: const InputDecoration(
                      hintText: 'Write a message...',
                      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    ),
                    onSubmitted: (_) => _sendEmbedded(),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton.icon(
                  onPressed: _sendEmbedded,
                  icon: const Icon(Icons.send_rounded, size: 17),
                  label: const Text('Send'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _sendEmbedded() {
    if (_embeddedChatCtrl != null && _msgCtrl.text.trim().isNotEmpty) {
      _embeddedChatCtrl!.sendMessage(_msgCtrl.text);
      _msgCtrl.clear();
    }
  }

  Widget _participantInfoPane() {
    final current = _enrichedRooms.where((r) => r['room_id'] == _selectedRoomId).firstOrNull;
    final name = current?['other_name']?.toString() ?? 'No selection';
    final role = current?['other_role']?.toString() ?? 'user';
    final email = current?['other_email']?.toString() ?? '';
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
    final isAdmin = currentUserRole == 'admin';

    return PortalSurfaceCard(
      padding: const EdgeInsets.all(20),
      radius: 22,
      child: Column(
        children: [
          const SizedBox(height: 8),
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: AppColors.gradientPrimary),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                initial,
                style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            name,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(height: 6),
          StatusPillBadge(label: role, color: AppColors.primary),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              QuickCircleAction(
                icon: Icons.refresh_rounded,
                label: 'Sync',
                color: AppColors.primary,
                onTap: _fetchRooms,
              ),
              QuickCircleAction(
                icon: isAdmin ? Icons.add_comment_rounded : Icons.gavel_rounded,
                label: isAdmin ? 'New Chat' : 'Dispute',
                color: AppColors.accent,
                onTap: isAdmin ? _startNewAdminChat : _startDisputeWithAdmin,
              ),
            ],
          ),
          const Divider(height: 28),
          if (email.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Email', style: TextStyle(fontSize: 11, color: AppColors.textHint)),
                  const SizedBox(height: 2),
                  Text(email, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
