/// 后端接口路径常量，方便前端仓储在切真实接口时统一引用。
class ApiPaths {
  static const defaultBearerToken = 'companion-dev-token';
  static const chatStream = '/api/chat/stream';
  static const chatSessions = '/api/chat/sessions';
  static const chatSessionItem = '/api/chat/sessions/{id}';
  static const chatSessionMessages = '/api/chat/sessions/{id}/messages';
  static const chatSessionSyncMessages = '/api/chat/sessions/{id}/messages';
  static const chatSessionClear = '/api/chat/sessions/{id}/clear';
  static const diaryMaterial = '/api/diary/material';
  static const diaryGenerate = '/api/diary/generate';
  static const diaryRegenerate = '/api/diary/regenerate';
  static const diaryList = '/api/diary/list';
  static const planCreate = '/api/plan/create';
  static const planParse = '/api/plan/parse';
  static const planList = '/api/plan/list';
  static const planItem = '/api/plan/{id}';
  static const moodStats = '/api/mood/stats';
  static const memoryList = '/api/memory/list';
}
