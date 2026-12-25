import '../protocol.dart';

int _intOf(Object? value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

double _doubleOf(Object? value, [double fallback = 0]) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? fallback;
  return fallback;
}

bool _boolOf(Object? value, [bool fallback = false]) =>
    value is bool ? value : fallback;

List<String> _stringsOf(Object? value) =>
    value is List ? [for (final item in value) if (item is String) item] : [];

/// Defensive client-side check matching the server's protected homework bot rule.
bool isProtectedStudyBot({String? id, String? name}) {
  final haystack = '${id ?? ''} ${name ?? ''}'.toLowerCase();
  return haystack.contains('study_telegram_agent') ||
      haystack.contains('мой бот') ||
      haystack.contains('учебный бот') ||
      haystack.contains('домашк');
}

String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes Б';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} КБ';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} МБ';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} ГБ';
}

class MentorCodingSlot {
  const MentorCodingSlot({
    required this.id,
    required this.label,
    required this.status,
    required this.hint,
    this.tier,
    this.available,
    this.reason,
    this.model,
    this.optIn = false,
  });

  final String id;
  final String label;
  final String status;
  final String hint;
  final int? tier;
  final bool? available;
  final String? reason;
  final String? model;
  final bool optIn;

  bool get isReady =>
      available == true || status == 'ready' || status == 'active';

  factory MentorCodingSlot.fromJson(Json json) => MentorCodingSlot(
    id: field(json, 'id') ?? '',
    label: field(json, 'label') ?? field(json, 'id') ?? '',
    status: field(json, 'status') ?? 'standby_slot',
    hint: field(json, 'hint') ?? '',
    tier: json['tier'] is num ? (json['tier'] as num).toInt() : null,
    available: json['available'] is bool ? json['available'] as bool : null,
    reason: field(json, 'reason'),
    model: field(json, 'model'),
    optIn: _boolOf(json['optIn']),
  );
}

class MentorTierItem {
  const MentorTierItem({
    required this.tier,
    required this.id,
    required this.label,
    required this.status,
    required this.summary,
    this.routes = const [],
    this.model,
    this.provider,
    this.slots = const [],
  });

  final int tier;
  final String id;
  final String label;
  final String status;
  final String summary;
  final List<String> routes;
  final String? model;
  final String? provider;
  final List<MentorCodingSlot> slots;

  factory MentorTierItem.fromJson(Json json) => MentorTierItem(
    tier: _intOf(json['tier'], 1),
    id: field(json, 'id') ?? '',
    label: field(json, 'label') ?? '',
    status: field(json, 'status') ?? 'unavailable',
    summary: field(json, 'summary') ?? '',
    routes: _stringsOf(json['routes']),
    model: field(json, 'model'),
    provider: field(json, 'provider'),
    slots: [
      for (final slot in objects(json['slots']))
        MentorCodingSlot.fromJson(slot),
    ],
  );
}

class MentorTierStatus {
  const MentorTierStatus({
    required this.checkedAt,
    required this.goModelOnline,
    required this.availableRoutes,
    required this.tiers,
  });

  final String checkedAt;
  final bool goModelOnline;
  final List<String> availableRoutes;
  final List<MentorTierItem> tiers;

  List<MentorCodingSlot> get allSlots => [
    for (final tier in tiers) ...tier.slots,
  ];

  factory MentorTierStatus.fromJson(Json json) => MentorTierStatus(
    checkedAt: field(json, 'checkedAt') ?? '',
    goModelOnline: _boolOf(json['goModelOnline']),
    availableRoutes: _stringsOf(json['availableRoutes']),
    tiers: [
      for (final item in objects(json['tiers'])) MentorTierItem.fromJson(item),
    ],
  );
}

class MentorMemoryEntry {
  const MentorMemoryEntry({
    required this.id,
    required this.kind,
    required this.scope,
    required this.title,
    required this.rule,
    required this.source,
    this.scopeId,
    this.domain,
    this.role,
    this.tags = const [],
    this.hits = 0,
    this.createdAt = '',
    this.updatedAt = '',
  });

  final String id;
  final String kind;
  final String scope;
  final String? scopeId;
  final String? domain;
  final String? role;
  final String title;
  final String rule;
  final String source;
  final List<String> tags;
  final int hits;
  final String createdAt;
  final String updatedAt;

  factory MentorMemoryEntry.fromJson(Json json) => MentorMemoryEntry(
    id: field(json, 'id') ?? '',
    kind: field(json, 'kind') ?? 'learning',
    scope: field(json, 'scope') ?? 'global',
    scopeId: field(json, 'scopeId'),
    domain: field(json, 'domain'),
    role: field(json, 'role'),
    title: field(json, 'title') ?? '',
    rule: field(json, 'rule') ?? '',
    source: field(json, 'source') ?? '',
    tags: _stringsOf(json['tags']),
    hits: _intOf(json['hits']),
    createdAt: field(json, 'createdAt') ?? '',
    updatedAt: field(json, 'updatedAt') ?? '',
  );
}

class MentorMemorySummary {
  const MentorMemorySummary({
    required this.learningsCount,
    required this.mistakesCount,
    this.recentLearnings = const [],
    this.recentMistakes = const [],
  });

  final int learningsCount;
  final int mistakesCount;
  final List<MentorMemoryEntry> recentLearnings;
  final List<MentorMemoryEntry> recentMistakes;

  int get totalCount => learningsCount + mistakesCount;

  factory MentorMemorySummary.fromJson(Json json) => MentorMemorySummary(
    learningsCount: _intOf(json['learningsCount']),
    mistakesCount: _intOf(json['mistakesCount']),
    recentLearnings: [
      for (final item in objects(json['recentLearnings']))
        MentorMemoryEntry.fromJson(item),
    ],
    recentMistakes: [
      for (final item in objects(json['recentMistakes']))
        MentorMemoryEntry.fromJson(item),
    ],
  );
}

class MentorRiskAssessment {
  const MentorRiskAssessment({
    required this.level,
    required this.autoExecute,
    required this.label,
    required this.reason,
    required this.reversible,
  });

  final String level;
  final bool autoExecute;
  final String label;
  final String reason;
  final bool reversible;

  bool get needsConfirmation => level == 'confirm' || !autoExecute;

  factory MentorRiskAssessment.fromJson(Json json) => MentorRiskAssessment(
    level: field(json, 'level') ?? 'confirm',
    autoExecute: _boolOf(json['autoExecute']),
    label: field(json, 'label') ?? 'Требует подтверждения',
    reason: field(json, 'reason') ?? '',
    reversible: _boolOf(json['reversible'], true),
  );
}

class MentorPendingAction {
  const MentorPendingAction({
    required this.id,
    required this.kind,
    required this.label,
    required this.description,
    required this.risk,
    this.targetBotId,
    this.targetDepartmentId,
    this.incidentId,
    this.projectGoal,
    this.threadId,
    this.status,
    this.createdAt,
  });

  final String id;
  final String kind;
  final String label;
  final String description;
  final MentorRiskAssessment risk;
  final String? targetBotId;
  final String? targetDepartmentId;
  final String? incidentId;
  final String? projectGoal;
  final String? threadId;
  final String? status;
  final String? createdAt;

  bool get isPending => status != 'executed' && status != 'dismissed';

  MentorPendingAction copyWith({String? status}) => MentorPendingAction(
    id: id,
    kind: kind,
    label: label,
    description: description,
    risk: risk,
    targetBotId: targetBotId,
    targetDepartmentId: targetDepartmentId,
    incidentId: incidentId,
    projectGoal: projectGoal,
    threadId: threadId,
    status: status ?? this.status,
    createdAt: createdAt,
  );

  factory MentorPendingAction.fromJson(Json json) => MentorPendingAction(
    id: field(json, 'id') ?? '',
    kind: field(json, 'kind') ?? 'fix_incident',
    label: field(json, 'label') ?? 'Подтвердить действие',
    description: field(json, 'description') ?? '',
    risk: MentorRiskAssessment.fromJson(object(json['risk']) ?? const {}),
    targetBotId: field(json, 'targetBotId'),
    targetDepartmentId: field(json, 'targetDepartmentId'),
    incidentId: field(json, 'incidentId'),
    projectGoal: field(json, 'projectGoal'),
    threadId: field(json, 'threadId'),
    status: field(json, 'status'),
    createdAt: field(json, 'createdAt'),
  );
}

class MentorDiagnosticFinding {
  const MentorDiagnosticFinding({
    required this.code,
    required this.severity,
    required this.title,
    required this.plainSummary,
    this.technicalDetail,
  });

  final String code;
  final String severity;
  final String title;
  final String plainSummary;
  final String? technicalDetail;

  factory MentorDiagnosticFinding.fromJson(Json json) =>
      MentorDiagnosticFinding(
        code: field(json, 'code') ?? '',
        severity: field(json, 'severity') ?? 'info',
        title: field(json, 'title') ?? '',
        plainSummary: field(json, 'plainSummary') ?? '',
        technicalDetail: field(json, 'technicalDetail'),
      );
}

class MentorDiagnosticReport {
  const MentorDiagnosticReport({
    required this.checkedAt,
    required this.rootCauseCode,
    required this.plainTitle,
    required this.plainExplanation,
    required this.findings,
    required this.autoFixed,
    this.autoFixSummary,
    this.pendingAction,
    this.antigravityPrompt,
    required this.goModelOnline,
    required this.memoryHits,
  });

  final String checkedAt;
  final String rootCauseCode;
  final String plainTitle;
  final String plainExplanation;
  final List<MentorDiagnosticFinding> findings;
  final bool autoFixed;
  final String? autoFixSummary;
  final MentorPendingAction? pendingAction;
  final String? antigravityPrompt;
  final bool goModelOnline;
  final int memoryHits;

  factory MentorDiagnosticReport.fromJson(Json json) {
    final pendingJson = object(json['pendingAction']);
    return MentorDiagnosticReport(
      checkedAt: field(json, 'checkedAt') ?? '',
      rootCauseCode: field(json, 'rootCauseCode') ?? '',
      plainTitle: field(json, 'plainTitle') ?? 'Диагностика завершена',
      plainExplanation: field(json, 'plainExplanation') ?? '',
      findings: [
        for (final item in objects(json['findings']))
          MentorDiagnosticFinding.fromJson(item),
      ],
      autoFixed: _boolOf(json['autoFixed']),
      autoFixSummary: field(json, 'autoFixSummary'),
      pendingAction: pendingJson == null
          ? null
          : MentorPendingAction.fromJson(pendingJson),
      antigravityPrompt: field(json, 'antigravityPrompt'),
      goModelOnline: _boolOf(json['goModelOnline']),
      memoryHits: _intOf(json['memoryHits']),
    );
  }
}

class MentorSupervisorIncident {
  const MentorSupervisorIncident({
    required this.id,
    required this.targetType,
    required this.targetId,
    required this.targetName,
    required this.threadId,
    required this.summary,
    required this.errorLog,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.resolutionReport,
    this.antigravityPrompt,
  });

  final String id;
  final String targetType;
  final String targetId;
  final String targetName;
  final String threadId;
  final String summary;
  final String errorLog;
  final String status;
  final String createdAt;
  final String updatedAt;
  final String? resolutionReport;
  final String? antigravityPrompt;

  bool get isOpen => status == 'open' || status == 'fixing';

  factory MentorSupervisorIncident.fromJson(Json json) =>
      MentorSupervisorIncident(
        id: field(json, 'id') ?? '',
        targetType: field(json, 'targetType') ?? 'bot',
        targetId: field(json, 'targetId') ?? '',
        targetName: field(json, 'targetName') ?? '',
        threadId: field(json, 'threadId') ?? '',
        summary: field(json, 'summary') ?? '',
        errorLog: field(json, 'errorLog') ?? '',
        status: field(json, 'status') ?? 'open',
        createdAt: field(json, 'createdAt') ?? '',
        updatedAt: field(json, 'updatedAt') ?? '',
        resolutionReport: field(json, 'resolutionReport'),
        antigravityPrompt: field(json, 'antigravityPrompt'),
      );
}

class MentorSupervisorActionSummary {
  const MentorSupervisorActionSummary({
    required this.kind,
    required this.label,
    required this.ok,
    this.detail,
  });

  final String kind;
  final String label;
  final String? detail;
  final bool ok;

  factory MentorSupervisorActionSummary.fromJson(Json json) =>
      MentorSupervisorActionSummary(
        kind: field(json, 'kind') ?? '',
        label: field(json, 'label') ?? '',
        detail: field(json, 'detail'),
        ok: _boolOf(json['ok'], true),
      );
}

class MentorSupervisorMessage {
  const MentorSupervisorMessage({
    required this.id,
    required this.threadId,
    required this.role,
    required this.text,
    this.actions = const [],
    this.antigravityPrompt,
    this.diagnostic,
    this.pendingAction,
    this.error = false,
    this.createdAt = '',
  });

  final String id;
  final String threadId;
  final String role;
  final String text;
  final List<MentorSupervisorActionSummary> actions;
  final String? antigravityPrompt;
  final MentorDiagnosticReport? diagnostic;
  final MentorPendingAction? pendingAction;
  final bool error;
  final String createdAt;

  factory MentorSupervisorMessage.fromJson(Json json) {
    final diagJson = object(json['diagnostic']);
    final pendingJson = object(json['pendingAction']);
    return MentorSupervisorMessage(
      id: field(json, 'id') ?? '',
      threadId: field(json, 'threadId') ?? '',
      role: field(json, 'role') ?? 'mentor',
      text: field(json, 'text') ?? '',
      actions: [
        for (final item in objects(json['actions']))
          MentorSupervisorActionSummary.fromJson(item),
      ],
      antigravityPrompt: field(json, 'antigravityPrompt'),
      diagnostic: diagJson == null
          ? null
          : MentorDiagnosticReport.fromJson(diagJson),
      pendingAction: pendingJson == null
          ? null
          : MentorPendingAction.fromJson(pendingJson),
      error: _boolOf(json['error']),
      createdAt: field(json, 'createdAt') ?? '',
    );
  }
}

class MentorSupervisorThreadSummary {
  const MentorSupervisorThreadSummary({
    required this.id,
    required this.kind,
    required this.title,
    this.subtitle,
    this.targetId,
    this.custom = false,
    this.openIncidentsCount = 0,
    this.messageCount = 0,
    this.lastMessageAt,
    this.messages = const [],
  });

  final String id;
  final String kind;
  final String title;
  final String? subtitle;
  final String? targetId;
  final bool custom;
  final int openIncidentsCount;
  final int messageCount;
  final String? lastMessageAt;
  final List<MentorSupervisorMessage> messages;

  factory MentorSupervisorThreadSummary.fromJson(Json json) =>
      MentorSupervisorThreadSummary(
        id: field(json, 'id') ?? '',
        kind: field(json, 'kind') ?? 'factory',
        title: field(json, 'title') ?? '',
        subtitle: field(json, 'subtitle'),
        targetId: field(json, 'targetId'),
        custom: _boolOf(json['custom']),
        openIncidentsCount: _intOf(json['openIncidentsCount']),
        messageCount: _intOf(json['messageCount']),
        lastMessageAt: field(json, 'lastMessageAt'),
        messages: [
          for (final msg in objects(json['messages']))
            MentorSupervisorMessage.fromJson(msg),
        ],
      );
}

class MentorSupervisorExcludedBot {
  const MentorSupervisorExcludedBot({
    required this.id,
    required this.name,
    required this.reason,
  });

  final String id;
  final String name;
  final String reason;

  factory MentorSupervisorExcludedBot.fromJson(Json json) =>
      MentorSupervisorExcludedBot(
        id: field(json, 'id') ?? '',
        name: field(json, 'name') ?? '',
        reason: field(json, 'reason') ?? '',
      );
}

class MentorAttentionItem {
  const MentorAttentionItem({
    required this.id,
    required this.kind,
    required this.priority,
    required this.title,
    required this.description,
    this.departmentId,
    this.projectId,
    this.botId,
    this.incidentId,
    this.pendingActionId,
    required this.actionLabel,
    this.risk,
    required this.createdAt,
  });

  final String id;
  final String kind;
  final String priority;
  final String title;
  final String description;
  final String? departmentId;
  final String? projectId;
  final String? botId;
  final String? incidentId;
  final String? pendingActionId;
  final String actionLabel;
  final MentorRiskAssessment? risk;
  final String createdAt;

  bool get isHighPriority => priority == 'high';
  bool get isPendingAction =>
      kind == 'pending_action' && (pendingActionId?.isNotEmpty ?? false);
  bool get isIncident =>
      kind == 'incident' && (incidentId?.isNotEmpty ?? false);
  bool get hasDepartment => departmentId?.isNotEmpty ?? false;

  factory MentorAttentionItem.fromJson(Json json) {
    final riskJson = object(json['risk']);
    return MentorAttentionItem(
      id: field(json, 'id') ?? '',
      kind: field(json, 'kind') ?? 'project_failed',
      priority: field(json, 'priority') ?? 'medium',
      title: field(json, 'title') ?? 'Требуется внимание',
      description: field(json, 'description') ?? '',
      departmentId: field(json, 'departmentId'),
      projectId: field(json, 'projectId'),
      botId: field(json, 'botId'),
      incidentId: field(json, 'incidentId'),
      pendingActionId: field(json, 'pendingActionId'),
      actionLabel: field(json, 'actionLabel') ?? 'Открыть',
      risk: riskJson == null ? null : MentorRiskAssessment.fromJson(riskJson),
      createdAt: field(json, 'createdAt') ?? '',
    );
  }
}

class MentorBusEvent {
  const MentorBusEvent({
    required this.id,
    required this.timestamp,
    required this.kind,
    required this.source,
    this.projectId,
    this.departmentId,
    this.botId,
    this.taskId,
    this.tier,
    required this.summary,
    this.data,
  });

  final String id;
  final String timestamp;
  final String kind;
  final String source;
  final String? projectId;
  final String? departmentId;
  final String? botId;
  final String? taskId;
  final int? tier;
  final String summary;
  final Json? data;

  factory MentorBusEvent.fromJson(Json json) => MentorBusEvent(
    id: field(json, 'id') ?? '',
    timestamp: field(json, 'timestamp') ?? '',
    kind: field(json, 'kind') ?? '',
    source: field(json, 'source') ?? 'supervisor',
    projectId: field(json, 'projectId'),
    departmentId: field(json, 'departmentId'),
    botId: field(json, 'botId'),
    taskId: field(json, 'taskId'),
    tier: json['tier'] is num ? (json['tier'] as num).toInt() : null,
    summary: field(json, 'summary') ?? '',
    data: object(json['data']),
  );
}

class DepartmentTaskItem {
  const DepartmentTaskItem({
    required this.id,
    required this.botId,
    required this.botName,
    required this.roleTitle,
    required this.task,
    required this.status,
    required this.output,
    required this.confidence,
    required this.routeOrModel,
    required this.tierUsed,
    this.toolCallsCount = 0,
    this.dependsOn = const [],
    this.nextTask,
    required this.kanbanColumn,
    this.attempts = 0,
    this.maxRetries = 0,
    this.appliedSkills = const [],
    this.harnessId,
  });

  final String id;
  final String botId;
  final String botName;
  final String roleTitle;
  final String task;
  final String status;
  final String output;
  final double confidence;
  final String routeOrModel;
  final int tierUsed;
  final int toolCallsCount;
  final List<String> dependsOn;
  final String? nextTask;
  final String kanbanColumn;
  final int attempts;
  final int maxRetries;
  final List<String> appliedSkills;
  final String? harnessId;

  factory DepartmentTaskItem.fromJson(Json json) {
    final rawStatus = field(json, 'status') ?? 'pending';
    final fallbackColumn = switch (rawStatus) {
      'done' => 'done',
      'failed' => 'failed',
      _ => 'todo',
    };
    return DepartmentTaskItem(
      id: field(json, 'id') ?? '',
      botId: field(json, 'botId') ?? '',
      botName: field(json, 'botName') ?? '',
      roleTitle: field(json, 'roleTitle') ?? '',
      task: field(json, 'task') ?? '',
      status: rawStatus,
      output: field(json, 'output') ?? '',
      confidence: _doubleOf(json['confidence']),
      routeOrModel: field(json, 'routeOrModel') ?? '',
      tierUsed: _intOf(json['tierUsed'], 1),
      toolCallsCount: _intOf(json['toolCallsCount']),
      dependsOn: _stringsOf(json['dependsOn']),
      nextTask: field(json, 'nextTask'),
      kanbanColumn: field(json, 'kanbanColumn') ?? fallbackColumn,
      attempts: _intOf(json['attempts']),
      maxRetries: _intOf(json['maxRetries']),
      appliedSkills: _stringsOf(json['appliedSkills']),
      harnessId: field(json, 'harnessId'),
    );
  }
}

class DepartmentAuditEntry {
  const DepartmentAuditEntry({
    required this.id,
    required this.timestamp,
    required this.actor,
    required this.action,
    this.taskId,
    this.tier,
    this.harnessId,
    required this.summary,
    this.details,
  });

  final String id;
  final String timestamp;
  final String actor;
  final String action;
  final String? taskId;
  final int? tier;
  final String? harnessId;
  final String summary;
  final Json? details;

  factory DepartmentAuditEntry.fromJson(Json json) => DepartmentAuditEntry(
    id: field(json, 'id') ?? '',
    timestamp: field(json, 'timestamp') ?? '',
    actor: field(json, 'actor') ?? '',
    action: field(json, 'action') ?? '',
    taskId: field(json, 'taskId'),
    tier: json['tier'] is num ? (json['tier'] as num).toInt() : null,
    harnessId: field(json, 'harnessId'),
    summary: field(json, 'summary') ?? '',
    details: object(json['details']),
  );
}

class DepartmentDagSummary {
  const DepartmentDagSummary({
    required this.totalNodes,
    required this.completedNodes,
    required this.failedNodes,
    required this.chainedTransitions,
    required this.executionOrder,
    required this.hasCycles,
    required this.aggregatePercent,
  });

  final int totalNodes;
  final int completedNodes;
  final int failedNodes;
  final int chainedTransitions;
  final List<String> executionOrder;
  final bool hasCycles;
  final int aggregatePercent;

  factory DepartmentDagSummary.fromJson(Json json) => DepartmentDagSummary(
    totalNodes: _intOf(json['totalNodes']),
    completedNodes: _intOf(json['completedNodes']),
    failedNodes: _intOf(json['failedNodes']),
    chainedTransitions: _intOf(json['chainedTransitions']),
    executionOrder: _stringsOf(json['executionOrder']),
    hasCycles: _boolOf(json['hasCycles']),
    aggregatePercent: _intOf(json['aggregatePercent']).clamp(0, 100),
  );
}

class MentorSkillEntry {
  const MentorSkillEntry({
    required this.id,
    this.schemaVersion = 1,
    this.departmentId,
    this.domain,
    this.role,
    required this.title,
    required this.description,
    this.triggerKeywords = const [],
    this.steps = const [],
    required this.verificationRule,
    this.sourceProjectId,
    required this.qualityScore,
    required this.rating,
    required this.usesCount,
    required this.successCount,
    this.createdAt = '',
    this.updatedAt = '',
  });

  final String id;
  final int schemaVersion;
  final String? departmentId;
  final String? domain;
  final String? role;
  final String title;
  final String description;
  final List<String> triggerKeywords;
  final List<String> steps;
  final String verificationRule;
  final String? sourceProjectId;
  final int qualityScore;
  final double rating;
  final int usesCount;
  final int successCount;
  final String createdAt;
  final String updatedAt;

  factory MentorSkillEntry.fromJson(Json json) => MentorSkillEntry(
    id: field(json, 'id') ?? '',
    schemaVersion: _intOf(json['schemaVersion'], 1),
    departmentId: field(json, 'departmentId'),
    domain: field(json, 'domain'),
    role: field(json, 'role'),
    title: field(json, 'title') ?? '',
    description: field(json, 'description') ?? '',
    triggerKeywords: _stringsOf(json['triggerKeywords']),
    steps: _stringsOf(json['steps']),
    verificationRule: field(json, 'verificationRule') ?? '',
    sourceProjectId: field(json, 'sourceProjectId'),
    qualityScore: _intOf(json['qualityScore'], 80),
    rating: _doubleOf(json['rating'], 4.0),
    usesCount: _intOf(json['usesCount'], 1),
    successCount: _intOf(json['successCount'], 1),
    createdAt: field(json, 'createdAt') ?? '',
    updatedAt: field(json, 'updatedAt') ?? '',
  );
}

class DepartmentProjectAuditData {
  const DepartmentProjectAuditData({
    required this.projectId,
    required this.departmentId,
    this.auditLog = const [],
    this.dag,
  });

  final String projectId;
  final String departmentId;
  final List<DepartmentAuditEntry> auditLog;
  final DepartmentDagSummary? dag;

  factory DepartmentProjectAuditData.fromJson(Json json) {
    final dagJson = object(json['dag']);
    return DepartmentProjectAuditData(
      projectId: field(json, 'projectId') ?? '',
      departmentId: field(json, 'departmentId') ?? '',
      auditLog: [
        for (final item in objects(json['auditLog']))
          DepartmentAuditEntry.fromJson(item),
      ],
      dag: dagJson == null ? null : DepartmentDagSummary.fromJson(dagJson),
    );
  }
}

class MentorOverview {
  const MentorOverview({
    required this.threads,
    required this.excludedBots,
    required this.tierStatus,
    required this.incidents,
    required this.openIncidentsCount,
    this.memorySummary,
    this.attentionQueue = const [],
    this.attentionCount = 0,
    this.skillsCount = 0,
    this.mentorVersion = '7.0',
    required this.updatedAt,
  });

  final List<MentorSupervisorThreadSummary> threads;
  final List<MentorSupervisorExcludedBot> excludedBots;
  final MentorTierStatus tierStatus;
  final List<MentorSupervisorIncident> incidents;
  final int openIncidentsCount;
  final MentorMemorySummary? memorySummary;
  final List<MentorAttentionItem> attentionQueue;
  final int attentionCount;
  final int skillsCount;
  final String mentorVersion;
  final String updatedAt;

  List<MentorSupervisorThreadSummary> get botThreads => [
    for (final thread in threads)
      if (thread.kind == 'bot' &&
          !isProtectedStudyBot(id: thread.targetId, name: thread.title))
        thread,
  ];

  MentorSupervisorThreadSummary? get factoryThread {
    for (final thread in threads) {
      if (thread.kind == 'factory' || thread.id == 'factory') return thread;
    }
    return null;
  }

  factory MentorOverview.fromJson(Json json) {
    final memoryJson = object(json['memorySummary']);
    final parsedAttention = [
      for (final item in objects(json['attentionQueue']))
        MentorAttentionItem.fromJson(item),
    ].where(
      (item) => !isProtectedStudyBot(id: item.botId, name: item.title),
    ).toList();
    return MentorOverview(
      threads: [
        for (final item in objects(json['threads']))
          MentorSupervisorThreadSummary.fromJson(item),
      ],
      excludedBots: [
        for (final item in objects(json['excludedBots']))
          MentorSupervisorExcludedBot.fromJson(item),
      ],
      tierStatus: MentorTierStatus.fromJson(
        object(json['tierStatus']) ?? const {},
      ),
      incidents: [
        for (final item in objects(json['incidents']))
          MentorSupervisorIncident.fromJson(item),
      ],
      openIncidentsCount: _intOf(json['openIncidentsCount']),
      memorySummary: memoryJson == null
          ? null
          : MentorMemorySummary.fromJson(memoryJson),
      attentionQueue: parsedAttention,
      attentionCount: _intOf(json['attentionCount'], parsedAttention.length),
      skillsCount: _intOf(json['skillsCount']),
      mentorVersion: field(json, 'mentorVersion') ?? '7.0',
      updatedAt: field(json, 'updatedAt') ?? '',
    );
  }
}

class MentorDepartmentRole {
  const MentorDepartmentRole({
    required this.botId,
    required this.roleTitle,
    required this.responsibility,
    this.botName,
  });

  final String botId;
  final String roleTitle;
  final String responsibility;
  final String? botName;

  factory MentorDepartmentRole.fromJson(Json json) => MentorDepartmentRole(
    botId: field(json, 'botId') ?? '',
    roleTitle: field(json, 'roleTitle') ?? '',
    responsibility: field(json, 'responsibility') ?? '',
    botName: field(json, 'botName'),
  );
}

class DepartmentProjectProgressStep {
  const DepartmentProjectProgressStep({
    required this.id,
    required this.role,
    required this.agentName,
    required this.label,
    required this.status,
    this.tier,
    this.summary,
    this.startedAt,
    this.finishedAt,
  });

  final String id;
  final String role;
  final String agentName;
  final String label;
  final String status;
  final String? tier;
  final String? summary;
  final String? startedAt;
  final String? finishedAt;

  factory DepartmentProjectProgressStep.fromJson(Json json) =>
      DepartmentProjectProgressStep(
        id: field(json, 'id') ?? '',
        role: field(json, 'role') ?? '',
        agentName: field(json, 'agentName') ?? '',
        label: field(json, 'label') ?? '',
        status: field(json, 'status') ?? 'pending',
        tier: field(json, 'tier'),
        summary: field(json, 'summary'),
        startedAt: field(json, 'startedAt'),
        finishedAt: field(json, 'finishedAt'),
      );
}

class DepartmentProjectProgress {
  const DepartmentProjectProgress({
    required this.percent,
    required this.currentStep,
    this.activeTier,
    required this.startedAt,
    required this.updatedAt,
    required this.steps,
  });

  final int percent;
  final String currentStep;
  final String? activeTier;
  final String startedAt;
  final String updatedAt;
  final List<DepartmentProjectProgressStep> steps;

  factory DepartmentProjectProgress.fromJson(Json json) =>
      DepartmentProjectProgress(
        percent: _intOf(json['percent']).clamp(0, 100),
        currentStep: field(json, 'currentStep') ?? '',
        activeTier: field(json, 'activeTier'),
        startedAt: field(json, 'startedAt') ?? '',
        updatedAt: field(json, 'updatedAt') ?? '',
        steps: [
          for (final item in objects(json['steps']))
            DepartmentProjectProgressStep.fromJson(item),
        ],
      );
}

class DepartmentOutputFile {
  const DepartmentOutputFile({
    required this.name,
    required this.size,
    required this.path,
    required this.relativePath,
    required this.url,
    required this.mimeType,
  });

  final String name;
  final int size;
  final String path;
  final String relativePath;
  final String url;
  final String mimeType;

  factory DepartmentOutputFile.fromJson(Json json) => DepartmentOutputFile(
    name: field(json, 'name') ?? '',
    size: _intOf(json['size']),
    path: field(json, 'path') ?? '',
    relativePath: field(json, 'relativePath') ?? '',
    url: field(json, 'url') ?? '',
    mimeType: field(json, 'mimeType') ?? 'application/octet-stream',
  );
}

class DepartmentQualityGateReport {
  const DepartmentQualityGateReport({
    required this.passed,
    required this.attempts,
    required this.maxAttempts,
    required this.returnedRoles,
    required this.defects,
    required this.summary,
  });

  final bool passed;
  final int attempts;
  final int maxAttempts;
  final List<String> returnedRoles;
  final List<String> defects;
  final String summary;

  bool get hadAutoReturn => attempts > 1 || returnedRoles.isNotEmpty;

  factory DepartmentQualityGateReport.fromJson(Json json) =>
      DepartmentQualityGateReport(
        passed: _boolOf(json['passed']),
        attempts: _intOf(json['attempts'], 1),
        maxAttempts: _intOf(json['maxAttempts'], 1),
        returnedRoles: _stringsOf(json['returnedRoles']),
        defects: _stringsOf(json['defects']),
        summary: field(json, 'summary') ?? '',
      );
}

class DepartmentProjectBoard {
  const DepartmentProjectBoard({
    required this.projectId,
    required this.departmentId,
    required this.title,
    required this.goal,
    required this.complexity,
    required this.estimatedTime,
    required this.confidence,
    required this.status,
    required this.roundsExecuted,
    required this.maxRounds,
    required this.finalSummary,
    required this.bossCallsCount,
    this.tasks = const [],
    this.progress,
    this.outputFiles = const [],
    this.qualityGate,
    this.auditLog = const [],
    this.dag,
    this.appliedSkillIds = const [],
    this.evolvedSkillIds = const [],
    this.needsAttention = false,
    this.attentionReason,
    this.error,
    required this.createdAt,
    required this.updatedAt,
  });

  final String projectId;
  final String departmentId;
  final String title;
  final String goal;
  final String complexity;
  final String estimatedTime;
  final double confidence;
  final String status;
  final int roundsExecuted;
  final int maxRounds;
  final String finalSummary;
  final int bossCallsCount;
  final List<DepartmentTaskItem> tasks;
  final DepartmentProjectProgress? progress;
  final List<DepartmentOutputFile> outputFiles;
  final DepartmentQualityGateReport? qualityGate;
  final List<DepartmentAuditEntry> auditLog;
  final DepartmentDagSummary? dag;
  final List<String> appliedSkillIds;
  final List<String> evolvedSkillIds;
  final bool needsAttention;
  final String? attentionReason;
  final String? error;
  final String createdAt;
  final String updatedAt;

  bool get isRunning => status == 'running';
  bool get isCompleted => status == 'completed';
  bool get isFailed => status == 'failed';

  /// Returns tasks in deterministic DAG execution order when available.
  List<DepartmentTaskItem> get orderedTasks {
    final order = dag?.executionOrder ?? const <String>[];
    if (order.isEmpty || tasks.length <= 1) return tasks;
    final byId = {for (final item in tasks) item.id: item};
    final ordered = <DepartmentTaskItem>[];
    final seen = <String>{};
    for (final id in order) {
      final found = byId[id];
      if (found != null && seen.add(id)) {
        ordered.add(found);
      }
    }
    for (final item in tasks) {
      if (seen.add(item.id)) ordered.add(item);
    }
    return ordered;
  }

  factory DepartmentProjectBoard.fromJson(Json json) {
    final progressJson = object(json['progress']);
    final gateJson = object(json['qualityGate']);
    final dagJson = object(json['dag']);
    return DepartmentProjectBoard(
      projectId: field(json, 'projectId') ?? '',
      departmentId: field(json, 'departmentId') ?? '',
      title: field(json, 'title') ?? '',
      goal: field(json, 'goal') ?? '',
      complexity: field(json, 'complexity') ?? 'medium',
      estimatedTime: field(json, 'estimatedTime') ?? '',
      confidence: _doubleOf(json['confidence']),
      status: field(json, 'status') ?? 'completed',
      roundsExecuted: _intOf(json['roundsExecuted']),
      maxRounds: _intOf(json['maxRounds'], 1),
      finalSummary: field(json, 'finalSummary') ?? '',
      bossCallsCount: _intOf(json['bossCallsCount']),
      tasks: [
        for (final item in objects(json['tasks']))
          DepartmentTaskItem.fromJson(item),
      ],
      progress: progressJson == null
          ? null
          : DepartmentProjectProgress.fromJson(progressJson),
      outputFiles: [
        for (final item in objects(json['outputFiles']))
          DepartmentOutputFile.fromJson(item),
      ],
      qualityGate: gateJson == null
          ? null
          : DepartmentQualityGateReport.fromJson(gateJson),
      auditLog: [
        for (final item in objects(json['auditLog']))
          DepartmentAuditEntry.fromJson(item),
      ],
      dag: dagJson == null ? null : DepartmentDagSummary.fromJson(dagJson),
      appliedSkillIds: _stringsOf(json['appliedSkillIds']),
      evolvedSkillIds: _stringsOf(json['evolvedSkillIds']),
      needsAttention: _boolOf(json['needsAttention']),
      attentionReason: field(json, 'attentionReason'),
      error: field(json, 'error'),
      createdAt: field(json, 'createdAt') ?? '',
      updatedAt: field(json, 'updatedAt') ?? '',
    );
  }
}

class MentorDepartmentSummary {
  const MentorDepartmentSummary({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.orchestratorBotId,
    required this.memberBotIds,
    required this.roles,
    required this.maxRounds,
    required this.createdAt,
    required this.updatedAt,
    required this.latestProjects,
  });

  final String id;
  final String name;
  final String description;
  final String icon;
  final String orchestratorBotId;
  final List<String> memberBotIds;
  final List<MentorDepartmentRole> roles;
  final int maxRounds;
  final String createdAt;
  final String updatedAt;
  final List<DepartmentProjectBoard> latestProjects;

  DepartmentProjectBoard? get latestProject =>
      latestProjects.isEmpty ? null : latestProjects.first;
  bool get hasRunningProject => latestProjects.any((p) => p.isRunning);
  int get specialistsCount =>
      memberBotIds.isNotEmpty ? memberBotIds.length : roles.length + 1;

  MentorDepartmentSummary copyWith({
    List<DepartmentProjectBoard>? latestProjects,
  }) => MentorDepartmentSummary(
    id: id,
    name: name,
    description: description,
    icon: icon,
    orchestratorBotId: orchestratorBotId,
    memberBotIds: memberBotIds,
    roles: roles,
    maxRounds: maxRounds,
    createdAt: createdAt,
    updatedAt: updatedAt,
    latestProjects: latestProjects ?? this.latestProjects,
  );

  factory MentorDepartmentSummary.fromJson(Json json) =>
      MentorDepartmentSummary(
        id: field(json, 'id') ?? '',
        name: field(json, 'name') ?? '',
        description: field(json, 'description') ?? '',
        icon: field(json, 'icon') ?? '✨',
        orchestratorBotId: field(json, 'orchestratorBotId') ?? '',
        memberBotIds: _stringsOf(json['memberBotIds']),
        roles: [
          for (final item in objects(json['roles']))
            MentorDepartmentRole.fromJson(item),
        ],
        maxRounds: _intOf(json['maxRounds'], 2),
        createdAt: field(json, 'createdAt') ?? '',
        updatedAt: field(json, 'updatedAt') ?? '',
        latestProjects: [
          for (final item in objects(json['latestProjects']))
            DepartmentProjectBoard.fromJson(item),
        ],
      );
}

class AgentPackImportResult {
  const AgentPackImportResult({
    required this.ok,
    this.department,
    required this.importedBotsCount,
    required this.importedSkillsCount,
  });

  final bool ok;
  final MentorDepartmentSummary? department;
  final int importedBotsCount;
  final int importedSkillsCount;

  factory AgentPackImportResult.fromJson(Json json) {
    final deptJson = object(json['department']);
    return AgentPackImportResult(
      ok: _boolOf(json['ok'], true),
      department: deptJson == null
          ? null
          : MentorDepartmentSummary.fromJson(deptJson),
      importedBotsCount: _intOf(json['importedBotsCount']),
      importedSkillsCount: _intOf(json['importedSkillsCount']),
    );
  }
}
