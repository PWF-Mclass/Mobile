import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../utils/colors.dart';
import '../screens/app/notifikasi_screen.dart';
import 'profile_avatar.dart';

class AppHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool showBackButton;
  final VoidCallback? onBack; // Tambahan parameter untuk aksi tombol back
  final int notificationFromTabIndex;

  const AppHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.showBackButton = true,
    this.onBack,
    this.notificationFromTabIndex = 0,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (showBackButton) ...[
          GestureDetector(
            onTap: onBack ?? () => Navigator.maybePop(context),
            child: const Icon(
              Icons.arrow_back,
              color: AppColors.primary,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        AppNotificationButton(fromTabIndex: notificationFromTabIndex),
        const ProfileAvatar(
          size: 44,
          borderColor: AppColors.primary,
          borderWidth: 1.5,
        ),
      ],
    );
  }
}

class AppNotificationButton extends StatefulWidget {
  const AppNotificationButton({super.key, this.fromTabIndex = 0});

  final int fromTabIndex;

  @override
  State<AppNotificationButton> createState() => _AppNotificationButtonState();
}

class _AppNotificationButtonState extends State<AppNotificationButton> {
  @override
  void initState() {
    super.initState();
    if (AuthService.instance.isAuthenticated) {
      AuthService.instance.fetchUnreadNotificationCount();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AuthService.instance,
      builder: (context, _) {
        final isAuth = AuthService.instance.isAuthenticated;
        final unreadCount = AuthService.instance.unreadNotificationCount;
        final showBadge = !isAuth || unreadCount > 0;

        return GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    NotifikasiScreen(fromTabIndex: widget.fromTabIndex),
              ),
            );
          },
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(
                  Icons.notifications_none_rounded,
                  color: AppColors.primary,
                  size: 24,
                ),
              ),
              if (showBadge)
                Positioned(
                  top: isAuth && unreadCount > 0 ? 4 : 8,
                  right: isAuth && unreadCount > 0 ? 4 : 8,
                  child: isAuth && unreadCount > 0
                      ? Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          constraints: const BoxConstraints(
                            minWidth: 16,
                            minHeight: 16,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.error,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                          child: Center(
                            child: Text(
                              unreadCount > 99 ? '99+' : '$unreadCount',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        )
                      : Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: AppColors.error,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                        ),
                ),
            ],
          ),
        );
      },
    );
  }
}
