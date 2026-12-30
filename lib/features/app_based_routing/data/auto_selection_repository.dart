import 'package:hiddify/core/model/region.dart';
import 'package:hiddify/features/app_based_routing/model/per_app_proxy_mode.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// [unreachable]: kept for API compatibility with callers.
enum AutoSelectionResult { success, failure, notFound, unreachable }

abstract interface class AutoSelectionRepository {
  Future<(Set<String>?, AutoSelectionResult)> getByAppProxyMode({required AppProxyMode mode, required Region region});
}

/// Disabled remote auto-selection so no external GitHub requests are made for Android GFW lists.
class AutoSelectionRepositoryImpl implements AutoSelectionRepository {
  AutoSelectionRepositoryImpl({required Ref ref});

  @override
  Future<(Set<String>?, AutoSelectionResult)> getByAppProxyMode({
    required AppProxyMode mode,
    required Region region,
  }) async {
    return (null, AutoSelectionResult.notFound);
  }
}
