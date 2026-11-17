import 'package:flutter/material.dart';

import '../models/student_profile.dart';
import '../services/auth_service.dart';
import '../utils/colors.dart';

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.size,
    this.borderColor = Colors.white,
    this.borderWidth = 2,
  });

  final double size;
  final Color borderColor;
  final double borderWidth;

  Widget _buildDefaultAvatar() {
    return ColoredBox(
      color: AppColors.primarySoft,
      child: Icon(
        Icons.person_rounded,
        size: size * 0.62,
        color: AppColors.primary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: StudentProfile.instance,
      builder: (context, _) {
        final photoBytes = StudentProfile.instance.photoBytes;
        final avatarUrl = StudentProfile.instance.avatarUrl;
        String? resolvedNetworkUrl;
        if (avatarUrl != null && avatarUrl.trim().isNotEmpty) {
          resolvedNetworkUrl = avatarUrl.startsWith('http')
              ? avatarUrl
              : '${AuthService.instance.serverOrigin}$avatarUrl';
        }

        return Container(
          width: size,
          height: size,
          padding: EdgeInsets.all(borderWidth),
          decoration: BoxDecoration(
            color: borderColor,
            shape: BoxShape.circle,
            border: Border.all(color: borderColor, width: borderWidth),
          ),
          child: ClipOval(
            child: photoBytes != null
                ? Image.memory(
                    photoBytes,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        _buildDefaultAvatar(),
                  )
                : resolvedNetworkUrl != null
                ? Image.network(
                    resolvedNetworkUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) =>
                        _buildDefaultAvatar(),
                  )
                : _buildDefaultAvatar(),
          ),
        );
      },
    );
  }
}
