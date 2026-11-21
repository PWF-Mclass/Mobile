import 'package:flutter/material.dart';

import '../../../services/auth_service.dart';
import '../../../utils/colors.dart';
import '../../../widgets/blur_background.dart';

class PengumumanDetailScreen extends StatefulWidget {
  final int? announcementId;
  final String tag;
  final Color tagColor;
  final Color tagBg;
  final String date;
  final String title;
  final String subtitle;
  final String body;
  final String source;

  const PengumumanDetailScreen({
    super.key,
    this.announcementId,
    required this.tag,
    required this.tagColor,
    required this.tagBg,
    required this.date,
    required this.title,
    required this.subtitle,
    required this.body,
    required this.source,
  });

  @override
  State<PengumumanDetailScreen> createState() => _PengumumanDetailScreenState();
}

class _PengumumanDetailScreenState extends State<PengumumanDetailScreen> {
  late String _tag;
  late String _date;
  late String _title;
  late String _subtitle;
  late String _body;
  late String _source;
  bool _isRefreshing = false;

  static const _shortMonths = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  @override
  void initState() {
    super.initState();
    _tag = widget.tag;
    _date = widget.date;
    _title = widget.title;
    _subtitle = widget.subtitle;
    _body = widget.body;
    _source = widget.source;

    if (widget.announcementId != null && AuthService.instance.isAuthenticated) {
      _refreshDetail(widget.announcementId!);
    }
  }

  String _formatDate(String ymd) {
    final dt = DateTime.tryParse(ymd);
    if (dt == null) return ymd;
    return '${dt.day} ${_shortMonths[dt.month - 1]} ${dt.year}';
  }

  Future<void> _refreshDetail(int id) async {
    setState(() => _isRefreshing = true);
    try {
      final detail = await AuthService.instance.fetchAnnouncementById(id);
      if (!mounted) return;
      final start = _formatDate(detail.publishDate);
      final end = detail.endDate != null && detail.endDate!.isNotEmpty
          ? _formatDate(detail.endDate!)
          : null;
      setState(() {
        _tag = detail.categoryLabel;
        _date = start;
        _title = detail.title;
        _subtitle = end != null && end != start
            ? 'Pelaksanaan: $start - $end'
            : 'Tanggal: $start';
        _body = detail.description;
        _source = detail.audience == 'semua'
            ? 'Sekolah (Semua Warga Sekolah)'
            : 'Sekolah (Target: ${detail.audience})';
      });
    } on ApiException catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err.message)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Gagal menyegarkan detail pengumuman dari server.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: BlurBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(
                        Icons.arrow_back,
                        color: AppColors.primary,
                      ),
                    ),
                    const Expanded(
                      child: Text(
                        'Detail Pengumuman',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (_isRefreshing)
                      const Padding(
                        padding: EdgeInsets.only(right: 16),
                        child: SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: widget.tagBg,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.campaign_outlined,
                              size: 12,
                              color: widget.tagColor,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _tag,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: widget.tagColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _title,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                          height: 1.3,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(
                            Icons.calendar_today_outlined,
                            size: 12,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _subtitle,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          Text(
                            _date,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Text(
                        _body,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textPrimary,
                          height: 1.7,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.person_outline,
                              size: 16,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Dipublikasikan oleh',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _source,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
