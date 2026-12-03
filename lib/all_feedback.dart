import 'package:flutter/material.dart';

import 'community_feedback.dart';

export 'community_feedback.dart';

/// Admin entry point (kept so admin_home.dart does not change).
/// Shows the same public feedback wall, with moderation switched on.
class AllFeedbackPage extends StatelessWidget {
  const AllFeedbackPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const CommunityFeedbackPage(adminMode: true);
  }
}