import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'memory_extraction_service.dart';

/// 记忆提炼服务提供者，后续切后端时只需要替换这一层实现。
final memoryExtractionServiceProvider = Provider<MemoryExtractionService>((ref) {
  return LocalMemoryExtractionService();
});
