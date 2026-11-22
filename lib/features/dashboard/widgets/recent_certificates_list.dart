import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/custom_card.dart';
import '../../../models/certificate.dart';

class RecentCertificatesList extends StatelessWidget {
  final List<Certificate> certificates;
  final Function(Certificate cert)? onCertificateTap;
  final VoidCallback? onAddTap;

  const RecentCertificatesList({
    super.key,
    required this.certificates,
    this.onCertificateTap,
    this.onAddTap,
  });

  @override
  Widget build(BuildContext context) {
    if (certificates.isEmpty) {
      return CustomCard(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
        borderRadius: 20,
        child: Center(
          child: Column(
            children: [
              Icon(
                Icons.workspace_premium_outlined,
                size: 32,
                color: AppColors.primaryPurple.withValues(alpha: 0.7),
              ),
              const SizedBox(height: 8),
              const Text(
                'No certificates added yet',
                style: TextStyle(
                  color: AppColors.primaryText,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Add verified industry certificates to showcase on your public portfolio.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.mutedText, fontSize: 12),
              ),
              if (onAddTap != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: onAddTap,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add Certificate', style: TextStyle(fontSize: 12)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryPurple,
                    side: const BorderSide(color: AppColors.border),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Column(
      children: certificates.map((cert) {
        DateTime? dt = DateTime.tryParse(cert.completionDate);
        final formattedDate = dt != null
            ? '${dt.day}/${dt.month}/${dt.year}'
            : cert.completionDate;
        final hasLink = cert.hasVerificationUrl;

        return CustomCard(
          onTap: () => onCertificateTap?.call(cert),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          borderRadius: 18,
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.primaryPurple.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.primaryPurple.withValues(alpha: 0.25),
                  ),
                ),
                child: const Icon(
                  Icons.card_membership_rounded,
                  color: AppColors.primaryPurple,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cert.name,
                      style: const TextStyle(
                        color: AppColors.primaryText,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            cert.issuingOrganization,
                            style: const TextStyle(
                              color: AppColors.secondaryText,
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          width: 3,
                          height: 3,
                          decoration: const BoxDecoration(
                            color: AppColors.mutedText,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          formattedDate,
                          style: const TextStyle(
                            color: AppColors.mutedText,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (hasLink)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.success.withValues(alpha: 0.3),
                      width: 0.8,
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.verified, size: 12, color: AppColors.success),
                      SizedBox(width: 4),
                      Text(
                        'Verified',
                        style: TextStyle(
                          color: AppColors.success,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.secondaryCard,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Text(
                    cert.category,
                    style: const TextStyle(
                      color: AppColors.secondaryText,
                      fontSize: 10.5,
                    ),
                  ),
                ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
