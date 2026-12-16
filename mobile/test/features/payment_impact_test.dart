import 'package:alumunion_app/features/give/presentation/payment_celebration.dart';
import 'package:alumunion_app/features/home/domain/home_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Campaign fund({double raised = 0, double target = 5000}) => Campaign(
    id: 'c',
    title: 'Library',
    deadline: DateTime(2027),
    targetAmount: target,
    collectedAmount: raised,
  );

  test('says how far a gift moved the fundraiser', () {
    expect(paymentImpact(fund(raised: 3100), 250), contains('from 62% to 67%'));
  });

  test('a gift too small to move the percentage is part of the total', () {
    expect(paymentImpact(fund(raised: 3100), 5), contains('is part of the'));
  });

  test('the gift that reaches the target says so', () {
    expect(paymentImpact(fund(raised: 4900), 100), contains('The target is reached'));
    expect(paymentImpact(fund(raised: 4900), 99), isNot(contains('reached')));
  });

  test('with no target there is no percentage', () {
    expect(paymentImpact(fund(raised: 800, target: 0), 200), contains('raised so far'));
  });

  test('dues count the member in with everyone who has paid', () {
    final dues = Campaign(
      id: 'd',
      title: 'Dues',
      deadline: DateTime(2027),
      isMembershipCampaign: true,
      paidCount: 76,
      totalEligibleMembers: 150,
    );
    expect(paymentImpact(dues, 150), "You're one of 77 out of 150 members who have paid.");
  });
}
