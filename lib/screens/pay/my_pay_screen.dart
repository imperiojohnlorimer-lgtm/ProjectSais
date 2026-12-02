import 'package:flutter/material.dart';

import '../../widgets/my_pay_card.dart';
import '../student_portal/student_page_widgets.dart';

/// The Student Assistant's pay on its own page: this month and the
/// semester, what the Head checks before the pay is approved (with the
/// corrected copy to send or take back), the latest payout, and the files
/// behind it. The dashboard shows the same card with a link here.
class MyPayScreen extends StatelessWidget {
  const MyPayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 600;
    final hPad = isMobile ? 16.0 : 32.0;
    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StudentPageTitle(
                title: 'My Pay',
                subtitle:
                    'Your hours, your pay, and what the Head checks before '
                    'it is approved.',
              ),
              SizedBox(height: 24),
              MyPayCard(),
              SizedBox(height: 18),
              MyPayFilesCard(),
            ],
          ),
        ),
      ),
    );
  }
}
