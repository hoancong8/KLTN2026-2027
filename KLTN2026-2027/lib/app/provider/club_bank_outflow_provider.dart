import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/ledger/club_bank_outflow.dart';
import '../../data/repositories/club_bank_outflow_repository_impl.dart';
import '../../domain/repositories/club_bank_outflow_repository.dart';
import '../provider.dart';

final clubBankOutflowRepositoryProvider = Provider<ClubBankOutflowRepository>(
  (ref) => ClubBankOutflowRepositoryImpl(ref.watch(dioProvider)),
);

final clubOutflowConnectionProvider = FutureProvider.autoDispose
    .family<ClubOutflowConnection, String>(
      (ref, club) =>
          ref.watch(clubBankOutflowRepositoryProvider).connection(club),
    );
