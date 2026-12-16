import '../domain/finance.dart';
import '../domain/life_record.dart';

abstract interface class FinanceStore {
  Future<FinanceData> readFinance();
  Future<void> saveAccount(MoneyAccount account);
  Future<void> saveMoneyEntry(MoneyEntry entry);
  Future<void> deleteMoneyEntry(String id);
  Future<void> saveSnapshot(BalanceSnapshot snapshot);
  Future<void> deleteSnapshot(String id);
  Future<void> saveBudget(MonthlyBudget budget);
  Future<void> deleteBudget(String month);
  Future<int> importAll(List<LifeRecord> records, FinanceData finance);
}
