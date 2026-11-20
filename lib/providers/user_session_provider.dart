import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/user_account.dart';
import '../services/user_session_service.dart';

final userSessionServiceProvider = Provider<UserSessionService>((ref) {
  return UserSessionService();
});

class CurrentUserNotifier extends AsyncNotifier<UserAccount?> {
  @override
  Future<UserAccount?> build() async {
    final service = ref.watch(userSessionServiceProvider);
    await service.init();
    if (!service.hasCompletedOnboarding) {
      return null;
    }
    return service.activeAccount;
  }

  Future<void> login(String email, [String? password]) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final service = ref.read(userSessionServiceProvider);
      final success = await service.login(email, password);
      if (!success) {
        throw Exception("Invalid credentials or account does not exist. Please sign up.");
      }
      return service.activeAccount;
    });
  }

  Future<void> signUp({
    required String name,
    required String email,
    String password = '',
    String gender = 'Prefer not to say',
    String phoneNumber = '',
    List<String> favoriteArtists = const [],
    List<String> favoritePodcasts = const [],
    int? avatarColorValue,
  }) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final service = ref.read(userSessionServiceProvider);
      final created = await service.createAccount(
        name: name,
        email: email,
        password: password,
        gender: gender,
        phoneNumber: phoneNumber,
        favoriteArtists: favoriteArtists,
        favoritePodcasts: favoritePodcasts,
        avatarColorValue: avatarColorValue,
      );
      return created;
    });
  }

  Future<void> logout() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final service = ref.read(userSessionServiceProvider);
      await service.logout();
      return null;
    });
  }

  Future<void> deleteAccount(String accountId) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final service = ref.read(userSessionServiceProvider);
      await service.deleteAccount(accountId);
      return service.activeAccount;
    });
  }

  Future<void> switchAccount(String accountId) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final service = ref.read(userSessionServiceProvider);
      await service.switchAccount(accountId);
      return service.activeAccount;
    });
  }

  Future<void> updateProfile({
    String? name,
    String? email,
    String? phoneNumber,
    String? memberId,
    int? avatarColorValue,
  }) async {
    final service = ref.read(userSessionServiceProvider);
    await service.updateActiveAccount(
      name: name,
      email: email,
      phoneNumber: phoneNumber,
      memberId: memberId,
      avatarColorValue: avatarColorValue,
    );
    state = AsyncValue.data(service.activeAccount);
  }

  Future<void> addPlaylist(String title, {String type = 'playlist', String? image}) async {
    final service = ref.read(userSessionServiceProvider);
    await service.addPlaylistToActiveUser(title, type: type, image: image);
    state = AsyncValue.data(service.activeAccount);
  }

  Future<void> savePlaylistTracks(String title, List<Map<String, dynamic>> tracks) async {
    final service = ref.read(userSessionServiceProvider);
    await service.savePlaylistTracks(title, tracks);
    state = AsyncValue.data(service.activeAccount);
  }

  Future<void> deletePlaylist(String title) async {
    final service = ref.read(userSessionServiceProvider);
    await service.deletePlaylist(title);
    state = AsyncValue.data(service.activeAccount);
  }

  Future<void> renamePlaylist(String oldTitle, String newTitle) async {
    final service = ref.read(userSessionServiceProvider);
    await service.renamePlaylist(oldTitle, newTitle);
    state = AsyncValue.data(service.activeAccount);
  }
}

final currentUserProvider = AsyncNotifierProvider<CurrentUserNotifier, UserAccount?>(CurrentUserNotifier.new);

final allAccountsProvider = Provider<List<UserAccount>>((ref) {
  // Watch currentUserProvider to trigger updates when accounts change
  ref.watch(currentUserProvider);
  final service = ref.watch(userSessionServiceProvider);
  return service.accounts;
});
