import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/theme.dart';
import '../../core_api/core_services.dart';

/// Takes a camera photo and copies it into app documents storage right away
/// (never a temp path, CLIENT_CONTRACTS.md §3.6). Returns the stored path.
Future<String?> captureEvidencePhoto(BuildContext context) async {
  final photos = context.read<CoreServices>().photos;
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    final x = await ImagePicker()
        .pickImage(source: ImageSource.camera, maxWidth: 1600, imageQuality: 75);
    if (x == null) return null;
    return await photos.persist(x.path);
  } catch (_) {
    messenger?.showSnackBar(const SnackBar(content: Text('Could not open the camera.')));
    return null;
  }
}

/// Photo slot: empty → "Take photo"; filled → thumbnail with retake.
class PhotoSlot extends StatelessWidget {
  const PhotoSlot({
    super.key,
    required this.label,
    required this.path,
    required this.onCapture,
    this.required = false,
    this.hint,
  });

  final String label;
  final String? path;
  final VoidCallback? onCapture;
  final bool required;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final has = path != null;
    return InkWell(
      onTap: onCapture,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: DropzyColors.surfaceAlt,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: (required && !has) ? DropzyColors.warning : DropzyColors.line),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 64,
                height: 64,
                child: has
                    ? Image.file(File(path!), fit: BoxFit.cover)
                    : const ColoredBox(
                        color: DropzyColors.primaryTint,
                        child: Icon(Icons.photo_camera_outlined, color: DropzyColors.primary)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label + (required ? ' (required)' : ''),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(has ? 'Photo saved on this phone · tap to retake' : (hint ?? 'Tap to take a photo'),
                      style: const TextStyle(color: DropzyColors.inkSoft, fontSize: 12.5)),
                ],
              ),
            ),
            Icon(has ? Icons.check_circle : Icons.add_a_photo_outlined,
                color: has ? DropzyColors.success : DropzyColors.inkSoft),
          ],
        ),
      ),
    );
  }
}
