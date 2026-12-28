import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../theme/app_colors.dart';

class CourseThumbnail extends StatelessWidget {
  const CourseThumbnail({
    super.key,
    required this.url,
    required this.category,
    this.width,
    this.height,
    this.borderRadius = BorderRadius.zero,
  });

  final String? url;
  final String category;
  final double? width;
  final double? height;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final resolved = (url != null && url!.isNotEmpty)
        ? AppConfig.resolveUrl(url!)
        : null;

    return ClipRRect(
      borderRadius: borderRadius,
      child: SizedBox(
        width: width,
        height: height,
        child: resolved == null
            ? _placeholder()
            : CachedNetworkImage(
                imageUrl: resolved,
                fit: BoxFit.cover,
                placeholder: (_, _) => _placeholder(),
                errorWidget: (_, _, _) => _placeholder(),
              ),
      ),
    );
  }

  Widget _placeholder() {
    final palette = _categoryGradient(category);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: palette,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Icon(
          Icons.school_rounded,
          color: Colors.white.withValues(alpha: 0.85),
          size: 32,
        ),
      ),
    );
  }

  List<Color> _categoryGradient(String category) {
    final hash = category.toLowerCase().hashCode.abs() % 4;
    return switch (hash) {
      0 => const [AppColors.primary, AppColors.primaryLight],
      1 => const [Color(0xFF0F766E), AppColors.secondary],
      2 => const [Color(0xFF4338CA), Color(0xFF6366F1)],
      _ => const [Color(0xFF1E3A8A), Color(0xFF0D9488)],
    };
  }
}
