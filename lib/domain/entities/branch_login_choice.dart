class BranchLoginChoice {
  const BranchLoginChoice({
    required this.id,
    required this.companyName,
    required this.companyCode,
    required this.branchName,
    required this.branchCode,
  });

  final String id;
  final String companyName;
  final String companyCode;
  final String branchName;
  final String branchCode;

  factory BranchLoginChoice.fromMap(Map<String, dynamic> row) =>
      BranchLoginChoice(
        id: row['id'] as String,
        companyName: row['company_name'] as String,
        companyCode: row['company_code'] as String,
        branchName: row['branch_name'] as String,
        branchCode: row['branch_code'] as String,
      );
}
