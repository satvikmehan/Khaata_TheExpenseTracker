import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/group_model.dart';
import '../models/month_model.dart';
import 'auth_service.dart';

class GroupService {
  static final GroupService instance = GroupService._internal();
  GroupService._internal();

  SharedPreferences? _prefs;

  // In-memory fallback for local demo/testing
  final List<GroupModel> _mockGroups = [];
  final Map<String, List<String>> _mockUserGroupOrders = {};
  final Map<String, bool> _summaryTrackOverrides = {};
  final Map<String, bool> _cashOverrides = {};
  final Set<String> _loadedCacheUsers = {};
  final StreamController<List<GroupModel>> _mockStreamController =
      StreamController<List<GroupModel>>.broadcast();

  Future<void> initialize() async {
    try {
      _prefs = await SharedPreferences.getInstance();
    } catch (_) {}
  }

  String _groupsCacheKey(String userId) => 'user_groups_cache_$userId';

  Map<String, dynamic> _groupToJsonMap(GroupModel g) => {
        'id': g.id,
        'name': g.name,
        'inviteCode': g.inviteCode,
        'members': g.members,
        'memberNames': g.memberNames,
        'maxMembers': g.maxMembers,
        'archivedBy': g.archivedBy,
        'summaryTrackedBy': g.summaryTrackedBy,
        'cashEnabled': g.cashEnabled,
        'createdAt': g.createdAt.millisecondsSinceEpoch,
      };

  void _ensureGroupsLoaded(String userId) {
    if (userId.isEmpty || _prefs == null || _loadedCacheUsers.contains(userId)) {
      return;
    }
    _loadedCacheUsers.add(userId);
    final raw = _prefs?.getString(_groupsCacheKey(userId));
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final list = decoded
          .whereType<Map>()
          .map((m) {
            final map = Map<String, dynamic>.from(m);
            return GroupModel.fromMap(map['id'] as String? ?? '', map);
          })
          .where((g) => g.id.isNotEmpty)
          .toList();
      _mergeGroupsIntoCache(list, overwriteExisting: false);
    } catch (_) {}
  }

  Future<void> _saveGroupsCache(String userId, List<GroupModel> groups) async {
    if (userId.isEmpty) return;
    _loadedCacheUsers.add(userId);
    try {
      _prefs ??= await SharedPreferences.getInstance();
      final encoded = jsonEncode(groups.map(_groupToJsonMap).toList());
      await _prefs?.setString(_groupsCacheKey(userId), encoded);
    } catch (_) {}
  }

  String _generateInviteCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random();
    return List.generate(6, (index) => chars[random.nextInt(chars.length)]).join();
  }

  List<GroupModel> sortGroupsByOrder(List<GroupModel> groups, List<String> order) {
    if (order.isEmpty) {
      final list = List<GroupModel>.from(groups);
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    }

    final orderIndex = <String, int>{};
    for (int i = 0; i < order.length; i++) {
      orderIndex[order[i]] = i;
    }

    final sorted = List<GroupModel>.from(groups);
    sorted.sort((a, b) {
      final idxA = orderIndex[a.id];
      final idxB = orderIndex[b.id];
      if (idxA != null && idxB != null) {
        return idxA.compareTo(idxB);
      }
      if (idxA == null && idxB != null) return -1;
      if (idxA != null && idxB == null) return 1;
      return b.createdAt.compareTo(a.createdAt);
    });
    return sorted;
  }

  List<String> getCachedUserGroupOrder(String userId) {
    if (_mockUserGroupOrders.containsKey(userId) && _mockUserGroupOrders[userId]!.isNotEmpty) {
      return _mockUserGroupOrders[userId]!;
    }
    final current = AuthService.instance.currentUser;
    if (current?.id == userId && current!.groupOrder.isNotEmpty) {
      return current.groupOrder;
    }
    final fromPrefs = _prefs?.getStringList('user_group_order_$userId') ??
        AuthService.instance.prefs?.getStringList('user_group_order_$userId');
    if (fromPrefs != null && fromPrefs.isNotEmpty) {
      _mockUserGroupOrders[userId] = List.from(fromPrefs);
      return fromPrefs;
    }
    return [];
  }

  List<GroupModel> getCachedUserGroups(String userId) {
    _ensureGroupsLoaded(userId);
    final userGroups = _mockGroups.where((g) => g.members.contains(userId)).toList();
    final order = getCachedUserGroupOrder(userId);
    return sortGroupsByOrder(userGroups, order);
  }

  void _mergeGroupsIntoCache(
    List<GroupModel> fetched, {
    bool overwriteExisting = true,
  }) {
    for (final g in fetched) {
      final idx = _mockGroups.indexWhere((existing) => existing.id == g.id);
      if (idx != -1) {
        if (overwriteExisting) {
          _mockGroups[idx] = g;
        }
      } else {
        _mockGroups.add(g);
      }
    }
  }

  Future<List<GroupModel>> getUserGroupsOnce(String userId) async {
    await initialize();
    _ensureGroupsLoaded(userId);
    if (Firebase.apps.isNotEmpty) {
      try {
        final snapshot = await FirebaseFirestore.instance
            .collection('groups')
            .where('members', arrayContains: userId)
            .get()
            .timeout(const Duration(seconds: 4));
        final groups = snapshot.docs
            .map((doc) => GroupModel.fromMap(doc.id, doc.data()))
            .toList();
        _mergeGroupsIntoCache(groups);
        final order = getCachedUserGroupOrder(userId);
        final sorted = sortGroupsByOrder(groups, order);
        await _saveGroupsCache(userId, sorted);
        _mockStreamController.add(List.from(_mockGroups));
        return sorted;
      } catch (_) {}
    }
    return getCachedUserGroups(userId);
  }

  Future<void> preloadForUser(String userId) async {
    if (userId.isEmpty) return;
    await getUserGroupsOnce(userId);
  }

  Future<void> saveUserGroupOrder(String userId, List<String> groupIds) async {
    _mockUserGroupOrders[userId] = List.from(groupIds);
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs?.setStringList('user_group_order_$userId', groupIds);
    await AuthService.instance.updateGroupOrder(groupIds);
    if (_mockGroups.isNotEmpty) {
      _mockStreamController.add(List.from(_mockGroups));
    }
  }

  Stream<List<GroupModel>> streamUserGroups(String userId) {
    if (Firebase.apps.isNotEmpty) {
      try {
        return FirebaseFirestore.instance
            .collection('groups')
            .where('members', arrayContains: userId)
            .snapshots()
            .map((snapshot) {
          final groups = snapshot.docs
              .map((doc) => GroupModel.fromMap(doc.id, doc.data()))
              .toList();
          _mergeGroupsIntoCache(groups);
          final order = getCachedUserGroupOrder(userId);
          final sorted = sortGroupsByOrder(groups, order);
          _saveGroupsCache(userId, sorted);
          return sorted;
        });
      } catch (_) {}
    }

    // Return in-memory stream filtered by user
    return _mockStreamController.stream.map((list) {
      final uGroups = list.where((g) => g.members.contains(userId)).toList();
      final ord = getCachedUserGroupOrder(userId);
      return sortGroupsByOrder(uGroups, ord);
    });
  }

  Future<GroupModel> createGroup({
    required String name,
    required String userId,
    String? userName,
    int maxMembers = 2,
    bool trackInSummary = false,
    bool cashEnabled = false,
  }) async {
    final clampedMax = maxMembers.clamp(1, 10);
    final inviteCode = clampedMax > 1 ? _generateInviteCode() : '';
    final now = DateTime.now();
    final trackedBy = trackInSummary ? [userId] : const <String>[];
    final creatorName = (userName != null && userName.trim().isNotEmpty)
        ? userName.trim()
        : (AuthService.instance.currentUser?.name ?? 'User');

    if (Firebase.apps.isNotEmpty) {
      try {
        final docRef = FirebaseFirestore.instance.collection('groups').doc();
        final group = GroupModel(
          id: docRef.id,
          name: name.trim(),
          inviteCode: inviteCode,
          members: [userId],
          memberNames: {userId: creatorName},
          maxMembers: clampedMax,
          summaryTrackedBy: trackedBy,
          cashEnabled: cashEnabled,
          createdAt: now,
        );

        await docRef.set(group.toMap());

        // Automatically initialize the current calendar month (YYYY-MM)
        final currentMonthKey = DateFormat('yyyy-MM').format(now);
        final initialMonth = MonthModel(
          id: currentMonthKey,
          total: 0.0,
          status: 'active',
          createdAt: now,
        );

        await docRef
            .collection('months')
            .doc(currentMonthKey)
            .set(initialMonth.toMap());

        _mockGroups.insert(0, group);
        await _saveGroupsCache(userId, getCachedUserGroups(userId));
        return group;
      } catch (_) {
        // Fall back to mock if Firestore is unreachable
      }
    }

    final mockGroup = GroupModel(
      id: 'grp_${DateTime.now().microsecondsSinceEpoch}_${Random().nextInt(999999)}',
      name: name.trim(),
      inviteCode: inviteCode,
      members: [userId],
      memberNames: {userId: creatorName},
      maxMembers: clampedMax,
      summaryTrackedBy: trackedBy,
      cashEnabled: cashEnabled,
      createdAt: now,
    );
    _mockGroups.insert(0, mockGroup);
    await _saveGroupsCache(userId, getCachedUserGroups(userId));
    _mockStreamController.add(List.from(_mockGroups));
    return mockGroup;
  }

  void clearMockData() {
    _mockGroups.clear();
    _mockUserGroupOrders.clear();
    _summaryTrackOverrides.clear();
    _cashOverrides.clear();
    _loadedCacheUsers.clear();
    _prefs = null;
    _mockStreamController.add(const []);
  }

  Future<GroupModel> joinGroupByCode({
    required String inviteCode,
    required String userId,
    String? userName,
  }) async {
    final cleanCode = inviteCode.trim().toUpperCase();
    if (cleanCode.isEmpty) {
      throw Exception('Please enter an invite code.');
    }
    final joiningName = (userName != null && userName.trim().isNotEmpty)
        ? userName.trim()
        : (AuthService.instance.currentUser?.name ?? 'Member');

    if (Firebase.apps.isNotEmpty) {
      try {
        final query = await FirebaseFirestore.instance
            .collection('groups')
            .where('inviteCode', isEqualTo: cleanCode)
            .limit(1)
            .get();

        if (query.docs.isEmpty) {
          throw Exception('No group found with invite code "$cleanCode".');
        }

        final doc = query.docs.first;
        final group = GroupModel.fromMap(doc.id, doc.data());

        if (group.members.contains(userId)) {
          throw Exception('You are already a member of this group.');
        }

        if (group.isFull) {
          throw Exception(
              'This room is full (maximum ${group.maxMembers} members reached).');
        }

        await doc.reference.update({
          'members': FieldValue.arrayUnion([userId]),
          'memberNames.$userId': joiningName,
        });

        final updatedNames = Map<String, String>.from(group.memberNames);
        updatedNames[userId] = joiningName;

        return GroupModel(
          id: group.id,
          name: group.name,
          inviteCode: group.inviteCode,
          members: [...group.members, userId],
          memberNames: updatedNames,
          maxMembers: group.maxMembers,
          createdAt: group.createdAt,
        );
      } catch (e) {
        if (e is Exception && !e.toString().contains('FirebaseException')) {
          rethrow;
        }
      }
    }

    // Mock search
    final index = _mockGroups.indexWhere(
      (g) => g.inviteCode.toUpperCase() == cleanCode,
    );
    if (index == -1) {
      throw Exception('No group found with invite code "$cleanCode".');
    }

    final group = _mockGroups[index];
    if (group.members.contains(userId)) {
      throw Exception('You are already a member of this group.');
    }
    if (group.isFull) {
      throw Exception('This room is full (maximum ${group.maxMembers} members reached).');
    }

    final updatedNames = Map<String, String>.from(group.memberNames);
    updatedNames[userId] = joiningName;

    final updated = GroupModel(
      id: group.id,
      name: group.name,
      inviteCode: group.inviteCode,
      members: [...group.members, userId],
      memberNames: updatedNames,
      maxMembers: group.maxMembers,
      createdAt: group.createdAt,
    );
    _mockGroups[index] = updated;
    _mockStreamController.add(List.from(_mockGroups));
    return updated;
  }

  // Rename a group on the front screen
  Future<void> renameGroup({
    required String groupId,
    required String newName,
  }) async {
    final cleanName = newName.trim();
    if (cleanName.isEmpty) return;

    final mockIdx = _mockGroups.indexWhere((g) => g.id == groupId);
    if (mockIdx != -1) {
      _mockGroups[mockIdx] = _mockGroups[mockIdx].copyWith(name: cleanName);
      _mockStreamController.add(List.from(_mockGroups));
    }

    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .update({'name': cleanName})
            .timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
  }

  // Archive a group for the current user (moves from front screen to Archived Groups)
  Future<void> archiveGroup({
    required String groupId,
    required String userId,
  }) async {
    final mockIdx = _mockGroups.indexWhere((g) => g.id == groupId);
    if (mockIdx != -1) {
      final current = _mockGroups[mockIdx];
      if (!current.archivedBy.contains(userId)) {
        _mockGroups[mockIdx] = current.copyWith(
          archivedBy: [...current.archivedBy, userId],
        );
        _mockStreamController.add(List.from(_mockGroups));
      }
    }

    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseFirestore.instance.collection('groups').doc(groupId).update({
          'archivedBy': FieldValue.arrayUnion([userId]),
        }).timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
  }

  // Unarchive / restore a group back to the front screen for the current user
  Future<void> unarchiveGroup({
    required String groupId,
    required String userId,
  }) async {
    final mockIdx = _mockGroups.indexWhere((g) => g.id == groupId);
    if (mockIdx != -1) {
      final current = _mockGroups[mockIdx];
      _mockGroups[mockIdx] = current.copyWith(
        archivedBy: current.archivedBy.where((id) => id != userId).toList(),
      );
      _mockStreamController.add(List.from(_mockGroups));
    }

    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseFirestore.instance.collection('groups').doc(groupId).update({
          'archivedBy': FieldValue.arrayRemove([userId]),
        }).timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
  }

  String _summaryTrackKey(String userId, String groupId) =>
      'group_summary_track_${userId}_$groupId';

  bool isGroupSummaryTracked(GroupModel group, String userId) {
    if (userId.isEmpty) return false;
    final key = '${userId}_${group.id}';
    if (_summaryTrackOverrides.containsKey(key)) {
      return _summaryTrackOverrides[key]!;
    }
    final fromPrefs = _prefs?.getBool(_summaryTrackKey(userId, group.id));
    if (fromPrefs != null) {
      _summaryTrackOverrides[key] = fromPrefs;
      return fromPrefs;
    }
    final mockIdx = _mockGroups.indexWhere((g) => g.id == group.id);
    if (mockIdx != -1) {
      return _mockGroups[mockIdx].isSummaryTrackedFor(userId);
    }
    return group.isSummaryTrackedFor(userId);
  }

  /// Toggles whether entries in [groupId] should be highlighted until moved to Summary.
  Future<void> setGroupSummaryTracking({
    required String groupId,
    required String userId,
    required bool enabled,
  }) async {
    if (userId.isEmpty || groupId.isEmpty) return;
    _summaryTrackOverrides['${userId}_$groupId'] = enabled;
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs?.setBool(_summaryTrackKey(userId, groupId), enabled);
    } catch (_) {}

    final mockIdx = _mockGroups.indexWhere((g) => g.id == groupId);
    if (mockIdx != -1) {
      final current = _mockGroups[mockIdx];
      final updatedList = enabled
          ? (current.summaryTrackedBy.contains(userId)
              ? current.summaryTrackedBy
              : [...current.summaryTrackedBy, userId])
          : current.summaryTrackedBy.where((id) => id != userId).toList();
      _mockGroups[mockIdx] = current.copyWith(summaryTrackedBy: updatedList);
      await _saveGroupsCache(userId, getCachedUserGroups(userId));
      _mockStreamController.add(List.from(_mockGroups));
    }

    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseFirestore.instance.collection('groups').doc(groupId).update({
          'summaryTrackedBy': enabled
              ? FieldValue.arrayUnion([userId])
              : FieldValue.arrayRemove([userId]),
        }).timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
  }

  String _cashEnabledKey(String groupId) => 'group_cash_enabled_$groupId';

  bool isGroupCashEnabled(GroupModel group) {
    if (_cashOverrides.containsKey(group.id)) {
      return _cashOverrides[group.id]!;
    }
    final fromPrefs = _prefs?.getBool(_cashEnabledKey(group.id));
    if (fromPrefs != null) {
      _cashOverrides[group.id] = fromPrefs;
      return fromPrefs;
    }
    final mockIdx = _mockGroups.indexWhere((g) => g.id == group.id);
    if (mockIdx != -1) {
      return _mockGroups[mockIdx].cashEnabled;
    }
    return group.cashEnabled;
  }

  /// Toggles whether the Cash ledger option is enabled for [groupId].
  Future<void> setGroupCashEnabled({
    required String groupId,
    required bool enabled,
    String userId = '',
  }) async {
    if (groupId.isEmpty) return;
    _cashOverrides[groupId] = enabled;

    final mockIdx = _mockGroups.indexWhere((g) => g.id == groupId);
    if (mockIdx != -1) {
      _mockGroups[mockIdx] = _mockGroups[mockIdx].copyWith(cashEnabled: enabled);
      _mockStreamController.add(List.from(_mockGroups));
    }

    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs?.setBool(_cashEnabledKey(groupId), enabled);
      if (mockIdx != -1 && userId.isNotEmpty) {
        await _saveGroupsCache(userId, getCachedUserGroups(userId));
      }
    } catch (_) {}

    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .update({'cashEnabled': enabled}).timeout(
              const Duration(seconds: 3),
            );
      } catch (_) {}
    }
  }

  // Delete a room/group and its associated records
  Future<void> deleteGroup(String groupId) async {
    if (Firebase.apps.isNotEmpty) {
      try {
        final groupRef = FirebaseFirestore.instance.collection('groups').doc(groupId);

        // Delete months and their transactions
        final monthsSnap = await groupRef.collection('months').get().timeout(const Duration(seconds: 2));
        for (final mDoc in monthsSnap.docs) {
          final txSnap = await mDoc.reference.collection('transactions').get().timeout(const Duration(seconds: 2));
          final batch = FirebaseFirestore.instance.batch();
          for (final tDoc in txSnap.docs) {
            batch.delete(tDoc.reference);
          }
          batch.delete(mDoc.reference);
          await batch.commit().timeout(const Duration(seconds: 2));
        }

        // Delete cash transactions
        final cashTxSnap = await groupRef.collection('cash_transactions').get().timeout(const Duration(seconds: 2));
        if (cashTxSnap.docs.isNotEmpty) {
          final batch = FirebaseFirestore.instance.batch();
          for (final cDoc in cashTxSnap.docs) {
            batch.delete(cDoc.reference);
          }
          await batch.commit().timeout(const Duration(seconds: 2));
        }

        // Delete cash summary if any
        try {
          await groupRef.collection('cash').doc('summary').delete().timeout(const Duration(seconds: 1));
        } catch (_) {}

        // Finally delete the group document
        await groupRef.delete().timeout(const Duration(seconds: 2));
      } catch (e) {
        // Fallback: try direct document deletion
        try {
          await FirebaseFirestore.instance.collection('groups').doc(groupId).delete().timeout(const Duration(seconds: 1));
        } catch (_) {}
      }
    }

    _mockGroups.removeWhere((g) => g.id == groupId);
    _mockStreamController.add(List.from(_mockGroups));
  }

  // Sync the current user's name onto a group document so other members can see it
  Future<void> syncCurrentUserNameToGroup(String groupId) async {
    final currentUser = AuthService.instance.currentUser;
    if (currentUser == null || currentUser.name.trim().isEmpty) return;

    final cleanName = currentUser.name.trim();

    if (Firebase.apps.isNotEmpty) {
      try {
        await FirebaseFirestore.instance.collection('groups').doc(groupId).update({
          'memberNames.${currentUser.id}': cleanName,
        }).timeout(const Duration(seconds: 3));
      } catch (_) {}
    } else {
      final mockIdx = _mockGroups.indexWhere((g) => g.id == groupId);
      if (mockIdx != -1) {
        final group = _mockGroups[mockIdx];
        final updatedNames = Map<String, String>.from(group.memberNames);
        updatedNames[currentUser.id] = cleanName;
        _mockGroups[mockIdx] = group.copyWith(memberNames: updatedNames);
      }
    }
  }

  // Retrieve names for members of a room
  Future<List<String>> getMemberNames(List<String> memberIds, {Map<String, String>? memberNamesMap}) async {
    final currentUserId = AuthService.instance.currentUser?.id;
    final currentUserName = AuthService.instance.currentUser?.name;
    final List<String> result = [];

    for (int i = 0; i < memberIds.length; i++) {
      final uid = memberIds[i];
      if (uid == currentUserId) {
        final name = (currentUserName != null && currentUserName.isNotEmpty)
            ? currentUserName
            : (memberNamesMap?[uid] ?? 'You');
        result.add('$name (You)');
        continue;
      }

      // 1. Check memberNamesMap on group
      if (memberNamesMap != null &&
          memberNamesMap.containsKey(uid) &&
          memberNamesMap[uid]!.trim().isNotEmpty) {
        result.add(memberNamesMap[uid]!.trim());
        continue;
      }

      // 2. Fallback to user collection lookup
      final user = await AuthService.instance.getUserById(uid);
      if (user != null && user.name.trim().isNotEmpty && !user.name.trim().startsWith('+')) {
        result.add(user.name.trim());
      } else {
        result.add('Member ${i + 1}');
      }
    }

    return result;
  }

  // Retrieve latest member names for group
  Future<List<String>> getGroupMemberNames(String groupId, List<String> fallbackMembers) async {
    List<String> members = fallbackMembers;
    Map<String, String> memberNames = {};
    final currentUserId = AuthService.instance.currentUser?.id;
    final currentUserName = AuthService.instance.currentUser?.name;

    if (Firebase.apps.isNotEmpty) {
      try {
        final groupDoc = await FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .get()
            .timeout(const Duration(seconds: 3));
        if (groupDoc.exists && groupDoc.data() != null) {
          final group = GroupModel.fromMap(groupDoc.id, groupDoc.data()!);
          members = group.members;
          memberNames = Map<String, String>.from(group.memberNames);

          // Self-heal: If current user's name is not in memberNames or is outdated, save it!
          if (currentUserId != null &&
              currentUserName != null &&
              currentUserName.isNotEmpty &&
              memberNames[currentUserId] != currentUserName) {
            memberNames[currentUserId] = currentUserName;
            try {
              await groupDoc.reference.update({
                'memberNames.$currentUserId': currentUserName,
              }).timeout(const Duration(seconds: 2));
            } catch (_) {}
          }
        }
      } catch (_) {}
    } else {
      final mockIdx = _mockGroups.indexWhere((g) => g.id == groupId);
      if (mockIdx != -1) {
        members = _mockGroups[mockIdx].members;
        memberNames = Map<String, String>.from(_mockGroups[mockIdx].memberNames);
        if (currentUserId != null && currentUserName != null && currentUserName.isNotEmpty) {
          memberNames[currentUserId] = currentUserName;
          _mockGroups[mockIdx] = _mockGroups[mockIdx].copyWith(memberNames: memberNames);
        }
      }
    }

    // Resolve each member's display name
    final List<String> result = [];
    final Map<String, String> missingFound = {};

    for (int i = 0; i < members.length; i++) {
      final uid = members[i];
      if (uid == currentUserId) {
        final name = (currentUserName != null && currentUserName.isNotEmpty)
            ? currentUserName
            : (memberNames[uid] ?? 'You');
        result.add('$name (You)');
        continue;
      }

      // Check memberNames on group
      if (memberNames.containsKey(uid) && memberNames[uid]!.trim().isNotEmpty) {
        result.add(memberNames[uid]!.trim());
        continue;
      }

      // Fallback: check users collection
      final user = await AuthService.instance.getUserById(uid);
      if (user != null && user.name.trim().isNotEmpty && !user.name.trim().startsWith('+')) {
        final resolvedName = user.name.trim();
        result.add(resolvedName);
        missingFound[uid] = resolvedName;
      } else {
        result.add('Member ${i + 1}');
      }
    }

    // If any missing names were found from users collection, cache them on group doc
    if (missingFound.isNotEmpty && Firebase.apps.isNotEmpty) {
      try {
        final updates = <String, dynamic>{};
        missingFound.forEach((uid, name) {
          updates['memberNames.$uid'] = name;
        });
        await FirebaseFirestore.instance
            .collection('groups')
            .doc(groupId)
            .update(updates)
            .timeout(const Duration(seconds: 2));
      } catch (_) {}
    }

    return result;
  }
}
