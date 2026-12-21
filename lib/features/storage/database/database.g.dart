// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $EventsTable extends Events with TableInfo<$EventsTable, Event> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $EventsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _sessionIdMeta =
      const VerificationMeta('sessionId');
  @override
  late final GeneratedColumn<String> sessionId = GeneratedColumn<String>(
      'session_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _participantIdMeta =
      const VerificationMeta('participantId');
  @override
  late final GeneratedColumn<String> participantId = GeneratedColumn<String>(
      'participant_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _eventTypeMeta =
      const VerificationMeta('eventType');
  @override
  late final GeneratedColumn<String> eventType = GeneratedColumn<String>(
      'event_type', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _timestampMeta =
      const VerificationMeta('timestamp');
  @override
  late final GeneratedColumn<DateTime> timestamp = GeneratedColumn<DateTime>(
      'timestamp', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _platformMeta =
      const VerificationMeta('platform');
  @override
  late final GeneratedColumn<String> platform = GeneratedColumn<String>(
      'platform', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _urlMeta = const VerificationMeta('url');
  @override
  late final GeneratedColumn<String> url = GeneratedColumn<String>(
      'url', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _dataMeta = const VerificationMeta('data');
  @override
  late final GeneratedColumn<String> data = GeneratedColumn<String>(
      'data', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _syncedMeta = const VerificationMeta('synced');
  @override
  late final GeneratedColumn<bool> synced = GeneratedColumn<bool>(
      'synced', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("synced" IN (0, 1))'),
      defaultValue: const Constant(false));
  static const VerificationMeta _syncRetryCountMeta =
      const VerificationMeta('syncRetryCount');
  @override
  late final GeneratedColumn<int> syncRetryCount = GeneratedColumn<int>(
      'sync_retry_count', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        sessionId,
        participantId,
        eventType,
        timestamp,
        platform,
        url,
        data,
        synced,
        syncRetryCount,
        createdAt
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'events';
  @override
  VerificationContext validateIntegrity(Insertable<Event> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('session_id')) {
      context.handle(_sessionIdMeta,
          sessionId.isAcceptableOrUnknown(data['session_id']!, _sessionIdMeta));
    } else if (isInserting) {
      context.missing(_sessionIdMeta);
    }
    if (data.containsKey('participant_id')) {
      context.handle(
          _participantIdMeta,
          participantId.isAcceptableOrUnknown(
              data['participant_id']!, _participantIdMeta));
    } else if (isInserting) {
      context.missing(_participantIdMeta);
    }
    if (data.containsKey('event_type')) {
      context.handle(_eventTypeMeta,
          eventType.isAcceptableOrUnknown(data['event_type']!, _eventTypeMeta));
    } else if (isInserting) {
      context.missing(_eventTypeMeta);
    }
    if (data.containsKey('timestamp')) {
      context.handle(_timestampMeta,
          timestamp.isAcceptableOrUnknown(data['timestamp']!, _timestampMeta));
    } else if (isInserting) {
      context.missing(_timestampMeta);
    }
    if (data.containsKey('platform')) {
      context.handle(_platformMeta,
          platform.isAcceptableOrUnknown(data['platform']!, _platformMeta));
    } else if (isInserting) {
      context.missing(_platformMeta);
    }
    if (data.containsKey('url')) {
      context.handle(
          _urlMeta, url.isAcceptableOrUnknown(data['url']!, _urlMeta));
    }
    if (data.containsKey('data')) {
      context.handle(
          _dataMeta, this.data.isAcceptableOrUnknown(data['data']!, _dataMeta));
    } else if (isInserting) {
      context.missing(_dataMeta);
    }
    if (data.containsKey('synced')) {
      context.handle(_syncedMeta,
          synced.isAcceptableOrUnknown(data['synced']!, _syncedMeta));
    }
    if (data.containsKey('sync_retry_count')) {
      context.handle(
          _syncRetryCountMeta,
          syncRetryCount.isAcceptableOrUnknown(
              data['sync_retry_count']!, _syncRetryCountMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Event map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Event(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      sessionId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}session_id'])!,
      participantId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}participant_id'])!,
      eventType: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}event_type'])!,
      timestamp: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}timestamp'])!,
      platform: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}platform'])!,
      url: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}url']),
      data: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}data'])!,
      synced: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}synced'])!,
      syncRetryCount: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}sync_retry_count'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
    );
  }

  @override
  $EventsTable createAlias(String alias) {
    return $EventsTable(attachedDatabase, alias);
  }
}

class Event extends DataClass implements Insertable<Event> {
  final String id;
  final String sessionId;
  final String participantId;
  final String eventType;
  final DateTime timestamp;
  final String platform;
  final String? url;
  final String data;
  final bool synced;
  final int syncRetryCount;
  final DateTime createdAt;
  const Event(
      {required this.id,
      required this.sessionId,
      required this.participantId,
      required this.eventType,
      required this.timestamp,
      required this.platform,
      this.url,
      required this.data,
      required this.synced,
      required this.syncRetryCount,
      required this.createdAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['session_id'] = Variable<String>(sessionId);
    map['participant_id'] = Variable<String>(participantId);
    map['event_type'] = Variable<String>(eventType);
    map['timestamp'] = Variable<DateTime>(timestamp);
    map['platform'] = Variable<String>(platform);
    if (!nullToAbsent || url != null) {
      map['url'] = Variable<String>(url);
    }
    map['data'] = Variable<String>(data);
    map['synced'] = Variable<bool>(synced);
    map['sync_retry_count'] = Variable<int>(syncRetryCount);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  EventsCompanion toCompanion(bool nullToAbsent) {
    return EventsCompanion(
      id: Value(id),
      sessionId: Value(sessionId),
      participantId: Value(participantId),
      eventType: Value(eventType),
      timestamp: Value(timestamp),
      platform: Value(platform),
      url: url == null && nullToAbsent ? const Value.absent() : Value(url),
      data: Value(data),
      synced: Value(synced),
      syncRetryCount: Value(syncRetryCount),
      createdAt: Value(createdAt),
    );
  }

  factory Event.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Event(
      id: serializer.fromJson<String>(json['id']),
      sessionId: serializer.fromJson<String>(json['sessionId']),
      participantId: serializer.fromJson<String>(json['participantId']),
      eventType: serializer.fromJson<String>(json['eventType']),
      timestamp: serializer.fromJson<DateTime>(json['timestamp']),
      platform: serializer.fromJson<String>(json['platform']),
      url: serializer.fromJson<String?>(json['url']),
      data: serializer.fromJson<String>(json['data']),
      synced: serializer.fromJson<bool>(json['synced']),
      syncRetryCount: serializer.fromJson<int>(json['syncRetryCount']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'sessionId': serializer.toJson<String>(sessionId),
      'participantId': serializer.toJson<String>(participantId),
      'eventType': serializer.toJson<String>(eventType),
      'timestamp': serializer.toJson<DateTime>(timestamp),
      'platform': serializer.toJson<String>(platform),
      'url': serializer.toJson<String?>(url),
      'data': serializer.toJson<String>(data),
      'synced': serializer.toJson<bool>(synced),
      'syncRetryCount': serializer.toJson<int>(syncRetryCount),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  Event copyWith(
          {String? id,
          String? sessionId,
          String? participantId,
          String? eventType,
          DateTime? timestamp,
          String? platform,
          Value<String?> url = const Value.absent(),
          String? data,
          bool? synced,
          int? syncRetryCount,
          DateTime? createdAt}) =>
      Event(
        id: id ?? this.id,
        sessionId: sessionId ?? this.sessionId,
        participantId: participantId ?? this.participantId,
        eventType: eventType ?? this.eventType,
        timestamp: timestamp ?? this.timestamp,
        platform: platform ?? this.platform,
        url: url.present ? url.value : this.url,
        data: data ?? this.data,
        synced: synced ?? this.synced,
        syncRetryCount: syncRetryCount ?? this.syncRetryCount,
        createdAt: createdAt ?? this.createdAt,
      );
  @override
  String toString() {
    return (StringBuffer('Event(')
          ..write('id: $id, ')
          ..write('sessionId: $sessionId, ')
          ..write('participantId: $participantId, ')
          ..write('eventType: $eventType, ')
          ..write('timestamp: $timestamp, ')
          ..write('platform: $platform, ')
          ..write('url: $url, ')
          ..write('data: $data, ')
          ..write('synced: $synced, ')
          ..write('syncRetryCount: $syncRetryCount, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, sessionId, participantId, eventType,
      timestamp, platform, url, data, synced, syncRetryCount, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Event &&
          other.id == this.id &&
          other.sessionId == this.sessionId &&
          other.participantId == this.participantId &&
          other.eventType == this.eventType &&
          other.timestamp == this.timestamp &&
          other.platform == this.platform &&
          other.url == this.url &&
          other.data == this.data &&
          other.synced == this.synced &&
          other.syncRetryCount == this.syncRetryCount &&
          other.createdAt == this.createdAt);
}

class EventsCompanion extends UpdateCompanion<Event> {
  final Value<String> id;
  final Value<String> sessionId;
  final Value<String> participantId;
  final Value<String> eventType;
  final Value<DateTime> timestamp;
  final Value<String> platform;
  final Value<String?> url;
  final Value<String> data;
  final Value<bool> synced;
  final Value<int> syncRetryCount;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const EventsCompanion({
    this.id = const Value.absent(),
    this.sessionId = const Value.absent(),
    this.participantId = const Value.absent(),
    this.eventType = const Value.absent(),
    this.timestamp = const Value.absent(),
    this.platform = const Value.absent(),
    this.url = const Value.absent(),
    this.data = const Value.absent(),
    this.synced = const Value.absent(),
    this.syncRetryCount = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  EventsCompanion.insert({
    required String id,
    required String sessionId,
    required String participantId,
    required String eventType,
    required DateTime timestamp,
    required String platform,
    this.url = const Value.absent(),
    required String data,
    this.synced = const Value.absent(),
    this.syncRetryCount = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        sessionId = Value(sessionId),
        participantId = Value(participantId),
        eventType = Value(eventType),
        timestamp = Value(timestamp),
        platform = Value(platform),
        data = Value(data);
  static Insertable<Event> custom({
    Expression<String>? id,
    Expression<String>? sessionId,
    Expression<String>? participantId,
    Expression<String>? eventType,
    Expression<DateTime>? timestamp,
    Expression<String>? platform,
    Expression<String>? url,
    Expression<String>? data,
    Expression<bool>? synced,
    Expression<int>? syncRetryCount,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sessionId != null) 'session_id': sessionId,
      if (participantId != null) 'participant_id': participantId,
      if (eventType != null) 'event_type': eventType,
      if (timestamp != null) 'timestamp': timestamp,
      if (platform != null) 'platform': platform,
      if (url != null) 'url': url,
      if (data != null) 'data': data,
      if (synced != null) 'synced': synced,
      if (syncRetryCount != null) 'sync_retry_count': syncRetryCount,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  EventsCompanion copyWith(
      {Value<String>? id,
      Value<String>? sessionId,
      Value<String>? participantId,
      Value<String>? eventType,
      Value<DateTime>? timestamp,
      Value<String>? platform,
      Value<String?>? url,
      Value<String>? data,
      Value<bool>? synced,
      Value<int>? syncRetryCount,
      Value<DateTime>? createdAt,
      Value<int>? rowid}) {
    return EventsCompanion(
      id: id ?? this.id,
      sessionId: sessionId ?? this.sessionId,
      participantId: participantId ?? this.participantId,
      eventType: eventType ?? this.eventType,
      timestamp: timestamp ?? this.timestamp,
      platform: platform ?? this.platform,
      url: url ?? this.url,
      data: data ?? this.data,
      synced: synced ?? this.synced,
      syncRetryCount: syncRetryCount ?? this.syncRetryCount,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sessionId.present) {
      map['session_id'] = Variable<String>(sessionId.value);
    }
    if (participantId.present) {
      map['participant_id'] = Variable<String>(participantId.value);
    }
    if (eventType.present) {
      map['event_type'] = Variable<String>(eventType.value);
    }
    if (timestamp.present) {
      map['timestamp'] = Variable<DateTime>(timestamp.value);
    }
    if (platform.present) {
      map['platform'] = Variable<String>(platform.value);
    }
    if (url.present) {
      map['url'] = Variable<String>(url.value);
    }
    if (data.present) {
      map['data'] = Variable<String>(data.value);
    }
    if (synced.present) {
      map['synced'] = Variable<bool>(synced.value);
    }
    if (syncRetryCount.present) {
      map['sync_retry_count'] = Variable<int>(syncRetryCount.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('EventsCompanion(')
          ..write('id: $id, ')
          ..write('sessionId: $sessionId, ')
          ..write('participantId: $participantId, ')
          ..write('eventType: $eventType, ')
          ..write('timestamp: $timestamp, ')
          ..write('platform: $platform, ')
          ..write('url: $url, ')
          ..write('data: $data, ')
          ..write('synced: $synced, ')
          ..write('syncRetryCount: $syncRetryCount, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SessionsTable extends Sessions with TableInfo<$SessionsTable, Session> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SessionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _participantIdMeta =
      const VerificationMeta('participantId');
  @override
  late final GeneratedColumn<String> participantId = GeneratedColumn<String>(
      'participant_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _startedAtMeta =
      const VerificationMeta('startedAt');
  @override
  late final GeneratedColumn<DateTime> startedAt = GeneratedColumn<DateTime>(
      'started_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _endedAtMeta =
      const VerificationMeta('endedAt');
  @override
  late final GeneratedColumn<DateTime> endedAt = GeneratedColumn<DateTime>(
      'ended_at', aliasedName, true,
      type: DriftSqlType.dateTime, requiredDuringInsert: false);
  static const VerificationMeta _eventCountMeta =
      const VerificationMeta('eventCount');
  @override
  late final GeneratedColumn<int> eventCount = GeneratedColumn<int>(
      'event_count', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _deviceInfoMeta =
      const VerificationMeta('deviceInfo');
  @override
  late final GeneratedColumn<String> deviceInfo = GeneratedColumn<String>(
      'device_info', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  @override
  List<GeneratedColumn> get $columns =>
      [id, participantId, startedAt, endedAt, eventCount, deviceInfo];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sessions';
  @override
  VerificationContext validateIntegrity(Insertable<Session> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('participant_id')) {
      context.handle(
          _participantIdMeta,
          participantId.isAcceptableOrUnknown(
              data['participant_id']!, _participantIdMeta));
    } else if (isInserting) {
      context.missing(_participantIdMeta);
    }
    if (data.containsKey('started_at')) {
      context.handle(_startedAtMeta,
          startedAt.isAcceptableOrUnknown(data['started_at']!, _startedAtMeta));
    } else if (isInserting) {
      context.missing(_startedAtMeta);
    }
    if (data.containsKey('ended_at')) {
      context.handle(_endedAtMeta,
          endedAt.isAcceptableOrUnknown(data['ended_at']!, _endedAtMeta));
    }
    if (data.containsKey('event_count')) {
      context.handle(
          _eventCountMeta,
          eventCount.isAcceptableOrUnknown(
              data['event_count']!, _eventCountMeta));
    }
    if (data.containsKey('device_info')) {
      context.handle(
          _deviceInfoMeta,
          deviceInfo.isAcceptableOrUnknown(
              data['device_info']!, _deviceInfoMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Session map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Session(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      participantId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}participant_id'])!,
      startedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}started_at'])!,
      endedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}ended_at']),
      eventCount: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}event_count'])!,
      deviceInfo: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}device_info']),
    );
  }

  @override
  $SessionsTable createAlias(String alias) {
    return $SessionsTable(attachedDatabase, alias);
  }
}

class Session extends DataClass implements Insertable<Session> {
  final String id;
  final String participantId;
  final DateTime startedAt;
  final DateTime? endedAt;
  final int eventCount;
  final String? deviceInfo;
  const Session(
      {required this.id,
      required this.participantId,
      required this.startedAt,
      this.endedAt,
      required this.eventCount,
      this.deviceInfo});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['participant_id'] = Variable<String>(participantId);
    map['started_at'] = Variable<DateTime>(startedAt);
    if (!nullToAbsent || endedAt != null) {
      map['ended_at'] = Variable<DateTime>(endedAt);
    }
    map['event_count'] = Variable<int>(eventCount);
    if (!nullToAbsent || deviceInfo != null) {
      map['device_info'] = Variable<String>(deviceInfo);
    }
    return map;
  }

  SessionsCompanion toCompanion(bool nullToAbsent) {
    return SessionsCompanion(
      id: Value(id),
      participantId: Value(participantId),
      startedAt: Value(startedAt),
      endedAt: endedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(endedAt),
      eventCount: Value(eventCount),
      deviceInfo: deviceInfo == null && nullToAbsent
          ? const Value.absent()
          : Value(deviceInfo),
    );
  }

  factory Session.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Session(
      id: serializer.fromJson<String>(json['id']),
      participantId: serializer.fromJson<String>(json['participantId']),
      startedAt: serializer.fromJson<DateTime>(json['startedAt']),
      endedAt: serializer.fromJson<DateTime?>(json['endedAt']),
      eventCount: serializer.fromJson<int>(json['eventCount']),
      deviceInfo: serializer.fromJson<String?>(json['deviceInfo']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'participantId': serializer.toJson<String>(participantId),
      'startedAt': serializer.toJson<DateTime>(startedAt),
      'endedAt': serializer.toJson<DateTime?>(endedAt),
      'eventCount': serializer.toJson<int>(eventCount),
      'deviceInfo': serializer.toJson<String?>(deviceInfo),
    };
  }

  Session copyWith(
          {String? id,
          String? participantId,
          DateTime? startedAt,
          Value<DateTime?> endedAt = const Value.absent(),
          int? eventCount,
          Value<String?> deviceInfo = const Value.absent()}) =>
      Session(
        id: id ?? this.id,
        participantId: participantId ?? this.participantId,
        startedAt: startedAt ?? this.startedAt,
        endedAt: endedAt.present ? endedAt.value : this.endedAt,
        eventCount: eventCount ?? this.eventCount,
        deviceInfo: deviceInfo.present ? deviceInfo.value : this.deviceInfo,
      );
  @override
  String toString() {
    return (StringBuffer('Session(')
          ..write('id: $id, ')
          ..write('participantId: $participantId, ')
          ..write('startedAt: $startedAt, ')
          ..write('endedAt: $endedAt, ')
          ..write('eventCount: $eventCount, ')
          ..write('deviceInfo: $deviceInfo')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id, participantId, startedAt, endedAt, eventCount, deviceInfo);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Session &&
          other.id == this.id &&
          other.participantId == this.participantId &&
          other.startedAt == this.startedAt &&
          other.endedAt == this.endedAt &&
          other.eventCount == this.eventCount &&
          other.deviceInfo == this.deviceInfo);
}

class SessionsCompanion extends UpdateCompanion<Session> {
  final Value<String> id;
  final Value<String> participantId;
  final Value<DateTime> startedAt;
  final Value<DateTime?> endedAt;
  final Value<int> eventCount;
  final Value<String?> deviceInfo;
  final Value<int> rowid;
  const SessionsCompanion({
    this.id = const Value.absent(),
    this.participantId = const Value.absent(),
    this.startedAt = const Value.absent(),
    this.endedAt = const Value.absent(),
    this.eventCount = const Value.absent(),
    this.deviceInfo = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SessionsCompanion.insert({
    required String id,
    required String participantId,
    required DateTime startedAt,
    this.endedAt = const Value.absent(),
    this.eventCount = const Value.absent(),
    this.deviceInfo = const Value.absent(),
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        participantId = Value(participantId),
        startedAt = Value(startedAt);
  static Insertable<Session> custom({
    Expression<String>? id,
    Expression<String>? participantId,
    Expression<DateTime>? startedAt,
    Expression<DateTime>? endedAt,
    Expression<int>? eventCount,
    Expression<String>? deviceInfo,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (participantId != null) 'participant_id': participantId,
      if (startedAt != null) 'started_at': startedAt,
      if (endedAt != null) 'ended_at': endedAt,
      if (eventCount != null) 'event_count': eventCount,
      if (deviceInfo != null) 'device_info': deviceInfo,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SessionsCompanion copyWith(
      {Value<String>? id,
      Value<String>? participantId,
      Value<DateTime>? startedAt,
      Value<DateTime?>? endedAt,
      Value<int>? eventCount,
      Value<String?>? deviceInfo,
      Value<int>? rowid}) {
    return SessionsCompanion(
      id: id ?? this.id,
      participantId: participantId ?? this.participantId,
      startedAt: startedAt ?? this.startedAt,
      endedAt: endedAt ?? this.endedAt,
      eventCount: eventCount ?? this.eventCount,
      deviceInfo: deviceInfo ?? this.deviceInfo,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (participantId.present) {
      map['participant_id'] = Variable<String>(participantId.value);
    }
    if (startedAt.present) {
      map['started_at'] = Variable<DateTime>(startedAt.value);
    }
    if (endedAt.present) {
      map['ended_at'] = Variable<DateTime>(endedAt.value);
    }
    if (eventCount.present) {
      map['event_count'] = Variable<int>(eventCount.value);
    }
    if (deviceInfo.present) {
      map['device_info'] = Variable<String>(deviceInfo.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SessionsCompanion(')
          ..write('id: $id, ')
          ..write('participantId: $participantId, ')
          ..write('startedAt: $startedAt, ')
          ..write('endedAt: $endedAt, ')
          ..write('eventCount: $eventCount, ')
          ..write('deviceInfo: $deviceInfo, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $OcrResultsTable extends OcrResults
    with TableInfo<$OcrResultsTable, OcrResult> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $OcrResultsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _eventIdMeta =
      const VerificationMeta('eventId');
  @override
  late final GeneratedColumn<String> eventId = GeneratedColumn<String>(
      'event_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _participantIdMeta =
      const VerificationMeta('participantId');
  @override
  late final GeneratedColumn<String> participantId = GeneratedColumn<String>(
      'participant_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _sessionIdMeta =
      const VerificationMeta('sessionId');
  @override
  late final GeneratedColumn<String> sessionId = GeneratedColumn<String>(
      'session_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _extractedTextMeta =
      const VerificationMeta('extractedText');
  @override
  late final GeneratedColumn<String> extractedText = GeneratedColumn<String>(
      'extracted_text', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _wordCountMeta =
      const VerificationMeta('wordCount');
  @override
  late final GeneratedColumn<int> wordCount = GeneratedColumn<int>(
      'word_count', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _processingTimeMsMeta =
      const VerificationMeta('processingTimeMs');
  @override
  late final GeneratedColumn<int> processingTimeMs = GeneratedColumn<int>(
      'processing_time_ms', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _capturedAtMeta =
      const VerificationMeta('capturedAt');
  @override
  late final GeneratedColumn<DateTime> capturedAt = GeneratedColumn<DateTime>(
      'captured_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _processedAtMeta =
      const VerificationMeta('processedAt');
  @override
  late final GeneratedColumn<DateTime> processedAt = GeneratedColumn<DateTime>(
      'processed_at', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  static const VerificationMeta _syncedMeta = const VerificationMeta('synced');
  @override
  late final GeneratedColumn<bool> synced = GeneratedColumn<bool>(
      'synced', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("synced" IN (0, 1))'),
      defaultValue: const Constant(false));
  @override
  List<GeneratedColumn> get $columns => [
        id,
        eventId,
        participantId,
        sessionId,
        extractedText,
        wordCount,
        processingTimeMs,
        capturedAt,
        processedAt,
        synced
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ocr_results';
  @override
  VerificationContext validateIntegrity(Insertable<OcrResult> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('event_id')) {
      context.handle(_eventIdMeta,
          eventId.isAcceptableOrUnknown(data['event_id']!, _eventIdMeta));
    } else if (isInserting) {
      context.missing(_eventIdMeta);
    }
    if (data.containsKey('participant_id')) {
      context.handle(
          _participantIdMeta,
          participantId.isAcceptableOrUnknown(
              data['participant_id']!, _participantIdMeta));
    } else if (isInserting) {
      context.missing(_participantIdMeta);
    }
    if (data.containsKey('session_id')) {
      context.handle(_sessionIdMeta,
          sessionId.isAcceptableOrUnknown(data['session_id']!, _sessionIdMeta));
    } else if (isInserting) {
      context.missing(_sessionIdMeta);
    }
    if (data.containsKey('extracted_text')) {
      context.handle(
          _extractedTextMeta,
          extractedText.isAcceptableOrUnknown(
              data['extracted_text']!, _extractedTextMeta));
    } else if (isInserting) {
      context.missing(_extractedTextMeta);
    }
    if (data.containsKey('word_count')) {
      context.handle(_wordCountMeta,
          wordCount.isAcceptableOrUnknown(data['word_count']!, _wordCountMeta));
    }
    if (data.containsKey('processing_time_ms')) {
      context.handle(
          _processingTimeMsMeta,
          processingTimeMs.isAcceptableOrUnknown(
              data['processing_time_ms']!, _processingTimeMsMeta));
    }
    if (data.containsKey('captured_at')) {
      context.handle(
          _capturedAtMeta,
          capturedAt.isAcceptableOrUnknown(
              data['captured_at']!, _capturedAtMeta));
    } else if (isInserting) {
      context.missing(_capturedAtMeta);
    }
    if (data.containsKey('processed_at')) {
      context.handle(
          _processedAtMeta,
          processedAt.isAcceptableOrUnknown(
              data['processed_at']!, _processedAtMeta));
    }
    if (data.containsKey('synced')) {
      context.handle(_syncedMeta,
          synced.isAcceptableOrUnknown(data['synced']!, _syncedMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  OcrResult map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return OcrResult(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      eventId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}event_id'])!,
      participantId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}participant_id'])!,
      sessionId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}session_id'])!,
      extractedText: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}extracted_text'])!,
      wordCount: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}word_count'])!,
      processingTimeMs: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}processing_time_ms']),
      capturedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}captured_at'])!,
      processedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}processed_at'])!,
      synced: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}synced'])!,
    );
  }

  @override
  $OcrResultsTable createAlias(String alias) {
    return $OcrResultsTable(attachedDatabase, alias);
  }
}

class OcrResult extends DataClass implements Insertable<OcrResult> {
  final String id;
  final String eventId;
  final String participantId;
  final String sessionId;
  final String extractedText;
  final int wordCount;
  final int? processingTimeMs;
  final DateTime capturedAt;
  final DateTime processedAt;
  final bool synced;
  const OcrResult(
      {required this.id,
      required this.eventId,
      required this.participantId,
      required this.sessionId,
      required this.extractedText,
      required this.wordCount,
      this.processingTimeMs,
      required this.capturedAt,
      required this.processedAt,
      required this.synced});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['event_id'] = Variable<String>(eventId);
    map['participant_id'] = Variable<String>(participantId);
    map['session_id'] = Variable<String>(sessionId);
    map['extracted_text'] = Variable<String>(extractedText);
    map['word_count'] = Variable<int>(wordCount);
    if (!nullToAbsent || processingTimeMs != null) {
      map['processing_time_ms'] = Variable<int>(processingTimeMs);
    }
    map['captured_at'] = Variable<DateTime>(capturedAt);
    map['processed_at'] = Variable<DateTime>(processedAt);
    map['synced'] = Variable<bool>(synced);
    return map;
  }

  OcrResultsCompanion toCompanion(bool nullToAbsent) {
    return OcrResultsCompanion(
      id: Value(id),
      eventId: Value(eventId),
      participantId: Value(participantId),
      sessionId: Value(sessionId),
      extractedText: Value(extractedText),
      wordCount: Value(wordCount),
      processingTimeMs: processingTimeMs == null && nullToAbsent
          ? const Value.absent()
          : Value(processingTimeMs),
      capturedAt: Value(capturedAt),
      processedAt: Value(processedAt),
      synced: Value(synced),
    );
  }

  factory OcrResult.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return OcrResult(
      id: serializer.fromJson<String>(json['id']),
      eventId: serializer.fromJson<String>(json['eventId']),
      participantId: serializer.fromJson<String>(json['participantId']),
      sessionId: serializer.fromJson<String>(json['sessionId']),
      extractedText: serializer.fromJson<String>(json['extractedText']),
      wordCount: serializer.fromJson<int>(json['wordCount']),
      processingTimeMs: serializer.fromJson<int?>(json['processingTimeMs']),
      capturedAt: serializer.fromJson<DateTime>(json['capturedAt']),
      processedAt: serializer.fromJson<DateTime>(json['processedAt']),
      synced: serializer.fromJson<bool>(json['synced']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'eventId': serializer.toJson<String>(eventId),
      'participantId': serializer.toJson<String>(participantId),
      'sessionId': serializer.toJson<String>(sessionId),
      'extractedText': serializer.toJson<String>(extractedText),
      'wordCount': serializer.toJson<int>(wordCount),
      'processingTimeMs': serializer.toJson<int?>(processingTimeMs),
      'capturedAt': serializer.toJson<DateTime>(capturedAt),
      'processedAt': serializer.toJson<DateTime>(processedAt),
      'synced': serializer.toJson<bool>(synced),
    };
  }

  OcrResult copyWith(
          {String? id,
          String? eventId,
          String? participantId,
          String? sessionId,
          String? extractedText,
          int? wordCount,
          Value<int?> processingTimeMs = const Value.absent(),
          DateTime? capturedAt,
          DateTime? processedAt,
          bool? synced}) =>
      OcrResult(
        id: id ?? this.id,
        eventId: eventId ?? this.eventId,
        participantId: participantId ?? this.participantId,
        sessionId: sessionId ?? this.sessionId,
        extractedText: extractedText ?? this.extractedText,
        wordCount: wordCount ?? this.wordCount,
        processingTimeMs: processingTimeMs.present
            ? processingTimeMs.value
            : this.processingTimeMs,
        capturedAt: capturedAt ?? this.capturedAt,
        processedAt: processedAt ?? this.processedAt,
        synced: synced ?? this.synced,
      );
  @override
  String toString() {
    return (StringBuffer('OcrResult(')
          ..write('id: $id, ')
          ..write('eventId: $eventId, ')
          ..write('participantId: $participantId, ')
          ..write('sessionId: $sessionId, ')
          ..write('extractedText: $extractedText, ')
          ..write('wordCount: $wordCount, ')
          ..write('processingTimeMs: $processingTimeMs, ')
          ..write('capturedAt: $capturedAt, ')
          ..write('processedAt: $processedAt, ')
          ..write('synced: $synced')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      eventId,
      participantId,
      sessionId,
      extractedText,
      wordCount,
      processingTimeMs,
      capturedAt,
      processedAt,
      synced);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OcrResult &&
          other.id == this.id &&
          other.eventId == this.eventId &&
          other.participantId == this.participantId &&
          other.sessionId == this.sessionId &&
          other.extractedText == this.extractedText &&
          other.wordCount == this.wordCount &&
          other.processingTimeMs == this.processingTimeMs &&
          other.capturedAt == this.capturedAt &&
          other.processedAt == this.processedAt &&
          other.synced == this.synced);
}

class OcrResultsCompanion extends UpdateCompanion<OcrResult> {
  final Value<String> id;
  final Value<String> eventId;
  final Value<String> participantId;
  final Value<String> sessionId;
  final Value<String> extractedText;
  final Value<int> wordCount;
  final Value<int?> processingTimeMs;
  final Value<DateTime> capturedAt;
  final Value<DateTime> processedAt;
  final Value<bool> synced;
  final Value<int> rowid;
  const OcrResultsCompanion({
    this.id = const Value.absent(),
    this.eventId = const Value.absent(),
    this.participantId = const Value.absent(),
    this.sessionId = const Value.absent(),
    this.extractedText = const Value.absent(),
    this.wordCount = const Value.absent(),
    this.processingTimeMs = const Value.absent(),
    this.capturedAt = const Value.absent(),
    this.processedAt = const Value.absent(),
    this.synced = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  OcrResultsCompanion.insert({
    required String id,
    required String eventId,
    required String participantId,
    required String sessionId,
    required String extractedText,
    this.wordCount = const Value.absent(),
    this.processingTimeMs = const Value.absent(),
    required DateTime capturedAt,
    this.processedAt = const Value.absent(),
    this.synced = const Value.absent(),
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        eventId = Value(eventId),
        participantId = Value(participantId),
        sessionId = Value(sessionId),
        extractedText = Value(extractedText),
        capturedAt = Value(capturedAt);
  static Insertable<OcrResult> custom({
    Expression<String>? id,
    Expression<String>? eventId,
    Expression<String>? participantId,
    Expression<String>? sessionId,
    Expression<String>? extractedText,
    Expression<int>? wordCount,
    Expression<int>? processingTimeMs,
    Expression<DateTime>? capturedAt,
    Expression<DateTime>? processedAt,
    Expression<bool>? synced,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (eventId != null) 'event_id': eventId,
      if (participantId != null) 'participant_id': participantId,
      if (sessionId != null) 'session_id': sessionId,
      if (extractedText != null) 'extracted_text': extractedText,
      if (wordCount != null) 'word_count': wordCount,
      if (processingTimeMs != null) 'processing_time_ms': processingTimeMs,
      if (capturedAt != null) 'captured_at': capturedAt,
      if (processedAt != null) 'processed_at': processedAt,
      if (synced != null) 'synced': synced,
      if (rowid != null) 'rowid': rowid,
    });
  }

  OcrResultsCompanion copyWith(
      {Value<String>? id,
      Value<String>? eventId,
      Value<String>? participantId,
      Value<String>? sessionId,
      Value<String>? extractedText,
      Value<int>? wordCount,
      Value<int?>? processingTimeMs,
      Value<DateTime>? capturedAt,
      Value<DateTime>? processedAt,
      Value<bool>? synced,
      Value<int>? rowid}) {
    return OcrResultsCompanion(
      id: id ?? this.id,
      eventId: eventId ?? this.eventId,
      participantId: participantId ?? this.participantId,
      sessionId: sessionId ?? this.sessionId,
      extractedText: extractedText ?? this.extractedText,
      wordCount: wordCount ?? this.wordCount,
      processingTimeMs: processingTimeMs ?? this.processingTimeMs,
      capturedAt: capturedAt ?? this.capturedAt,
      processedAt: processedAt ?? this.processedAt,
      synced: synced ?? this.synced,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (eventId.present) {
      map['event_id'] = Variable<String>(eventId.value);
    }
    if (participantId.present) {
      map['participant_id'] = Variable<String>(participantId.value);
    }
    if (sessionId.present) {
      map['session_id'] = Variable<String>(sessionId.value);
    }
    if (extractedText.present) {
      map['extracted_text'] = Variable<String>(extractedText.value);
    }
    if (wordCount.present) {
      map['word_count'] = Variable<int>(wordCount.value);
    }
    if (processingTimeMs.present) {
      map['processing_time_ms'] = Variable<int>(processingTimeMs.value);
    }
    if (capturedAt.present) {
      map['captured_at'] = Variable<DateTime>(capturedAt.value);
    }
    if (processedAt.present) {
      map['processed_at'] = Variable<DateTime>(processedAt.value);
    }
    if (synced.present) {
      map['synced'] = Variable<bool>(synced.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OcrResultsCompanion(')
          ..write('id: $id, ')
          ..write('eventId: $eventId, ')
          ..write('participantId: $participantId, ')
          ..write('sessionId: $sessionId, ')
          ..write('extractedText: $extractedText, ')
          ..write('wordCount: $wordCount, ')
          ..write('processingTimeMs: $processingTimeMs, ')
          ..write('capturedAt: $capturedAt, ')
          ..write('processedAt: $processedAt, ')
          ..write('synced: $synced, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $HtmlCapturesTable extends HtmlCaptures
    with TableInfo<$HtmlCapturesTable, HtmlCapture> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HtmlCapturesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _eventIdMeta =
      const VerificationMeta('eventId');
  @override
  late final GeneratedColumn<String> eventId = GeneratedColumn<String>(
      'event_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _participantIdMeta =
      const VerificationMeta('participantId');
  @override
  late final GeneratedColumn<String> participantId = GeneratedColumn<String>(
      'participant_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _sessionIdMeta =
      const VerificationMeta('sessionId');
  @override
  late final GeneratedColumn<String> sessionId = GeneratedColumn<String>(
      'session_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _htmlHashMeta =
      const VerificationMeta('htmlHash');
  @override
  late final GeneratedColumn<String> htmlHash = GeneratedColumn<String>(
      'html_hash', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _filePathMeta =
      const VerificationMeta('filePath');
  @override
  late final GeneratedColumn<String> filePath = GeneratedColumn<String>(
      'file_path', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _charCountMeta =
      const VerificationMeta('charCount');
  @override
  late final GeneratedColumn<int> charCount = GeneratedColumn<int>(
      'char_count', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _urlMeta = const VerificationMeta('url');
  @override
  late final GeneratedColumn<String> url = GeneratedColumn<String>(
      'url', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _platformMeta =
      const VerificationMeta('platform');
  @override
  late final GeneratedColumn<String> platform = GeneratedColumn<String>(
      'platform', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _capturedAtMeta =
      const VerificationMeta('capturedAt');
  @override
  late final GeneratedColumn<DateTime> capturedAt = GeneratedColumn<DateTime>(
      'captured_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _syncedMeta = const VerificationMeta('synced');
  @override
  late final GeneratedColumn<bool> synced = GeneratedColumn<bool>(
      'synced', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("synced" IN (0, 1))'),
      defaultValue: const Constant(false));
  static const VerificationMeta _failureCountMeta =
      const VerificationMeta('failureCount');
  @override
  late final GeneratedColumn<int> failureCount = GeneratedColumn<int>(
      'failure_count', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  @override
  List<GeneratedColumn> get $columns => [
        id,
        eventId,
        participantId,
        sessionId,
        htmlHash,
        filePath,
        charCount,
        url,
        platform,
        capturedAt,
        synced,
        failureCount
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'html_captures';
  @override
  VerificationContext validateIntegrity(Insertable<HtmlCapture> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('event_id')) {
      context.handle(_eventIdMeta,
          eventId.isAcceptableOrUnknown(data['event_id']!, _eventIdMeta));
    } else if (isInserting) {
      context.missing(_eventIdMeta);
    }
    if (data.containsKey('participant_id')) {
      context.handle(
          _participantIdMeta,
          participantId.isAcceptableOrUnknown(
              data['participant_id']!, _participantIdMeta));
    } else if (isInserting) {
      context.missing(_participantIdMeta);
    }
    if (data.containsKey('session_id')) {
      context.handle(_sessionIdMeta,
          sessionId.isAcceptableOrUnknown(data['session_id']!, _sessionIdMeta));
    } else if (isInserting) {
      context.missing(_sessionIdMeta);
    }
    if (data.containsKey('html_hash')) {
      context.handle(_htmlHashMeta,
          htmlHash.isAcceptableOrUnknown(data['html_hash']!, _htmlHashMeta));
    } else if (isInserting) {
      context.missing(_htmlHashMeta);
    }
    if (data.containsKey('file_path')) {
      context.handle(_filePathMeta,
          filePath.isAcceptableOrUnknown(data['file_path']!, _filePathMeta));
    } else if (isInserting) {
      context.missing(_filePathMeta);
    }
    if (data.containsKey('char_count')) {
      context.handle(_charCountMeta,
          charCount.isAcceptableOrUnknown(data['char_count']!, _charCountMeta));
    }
    if (data.containsKey('url')) {
      context.handle(
          _urlMeta, url.isAcceptableOrUnknown(data['url']!, _urlMeta));
    }
    if (data.containsKey('platform')) {
      context.handle(_platformMeta,
          platform.isAcceptableOrUnknown(data['platform']!, _platformMeta));
    } else if (isInserting) {
      context.missing(_platformMeta);
    }
    if (data.containsKey('captured_at')) {
      context.handle(
          _capturedAtMeta,
          capturedAt.isAcceptableOrUnknown(
              data['captured_at']!, _capturedAtMeta));
    } else if (isInserting) {
      context.missing(_capturedAtMeta);
    }
    if (data.containsKey('synced')) {
      context.handle(_syncedMeta,
          synced.isAcceptableOrUnknown(data['synced']!, _syncedMeta));
    }
    if (data.containsKey('failure_count')) {
      context.handle(
          _failureCountMeta,
          failureCount.isAcceptableOrUnknown(
              data['failure_count']!, _failureCountMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  HtmlCapture map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HtmlCapture(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      eventId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}event_id'])!,
      participantId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}participant_id'])!,
      sessionId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}session_id'])!,
      htmlHash: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}html_hash'])!,
      filePath: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}file_path'])!,
      charCount: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}char_count'])!,
      url: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}url']),
      platform: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}platform'])!,
      capturedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}captured_at'])!,
      synced: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}synced'])!,
      failureCount: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}failure_count'])!,
    );
  }

  @override
  $HtmlCapturesTable createAlias(String alias) {
    return $HtmlCapturesTable(attachedDatabase, alias);
  }
}

class HtmlCapture extends DataClass implements Insertable<HtmlCapture> {
  final String id;
  final String eventId;
  final String participantId;
  final String sessionId;
  final String htmlHash;
  final String filePath;
  final int charCount;
  final String? url;
  final String platform;
  final DateTime capturedAt;
  final bool synced;

  /// Upload attempts that failed, across launches. Orders the unsent queue so
  /// a page that keeps failing stops blocking newer ones (2026-12-21).
  final int failureCount;
  const HtmlCapture(
      {required this.id,
      required this.eventId,
      required this.participantId,
      required this.sessionId,
      required this.htmlHash,
      required this.filePath,
      required this.charCount,
      this.url,
      required this.platform,
      required this.capturedAt,
      required this.synced,
      required this.failureCount});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['event_id'] = Variable<String>(eventId);
    map['participant_id'] = Variable<String>(participantId);
    map['session_id'] = Variable<String>(sessionId);
    map['html_hash'] = Variable<String>(htmlHash);
    map['file_path'] = Variable<String>(filePath);
    map['char_count'] = Variable<int>(charCount);
    if (!nullToAbsent || url != null) {
      map['url'] = Variable<String>(url);
    }
    map['platform'] = Variable<String>(platform);
    map['captured_at'] = Variable<DateTime>(capturedAt);
    map['synced'] = Variable<bool>(synced);
    map['failure_count'] = Variable<int>(failureCount);
    return map;
  }

  HtmlCapturesCompanion toCompanion(bool nullToAbsent) {
    return HtmlCapturesCompanion(
      id: Value(id),
      eventId: Value(eventId),
      participantId: Value(participantId),
      sessionId: Value(sessionId),
      htmlHash: Value(htmlHash),
      filePath: Value(filePath),
      charCount: Value(charCount),
      url: url == null && nullToAbsent ? const Value.absent() : Value(url),
      platform: Value(platform),
      capturedAt: Value(capturedAt),
      synced: Value(synced),
      failureCount: Value(failureCount),
    );
  }

  factory HtmlCapture.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HtmlCapture(
      id: serializer.fromJson<String>(json['id']),
      eventId: serializer.fromJson<String>(json['eventId']),
      participantId: serializer.fromJson<String>(json['participantId']),
      sessionId: serializer.fromJson<String>(json['sessionId']),
      htmlHash: serializer.fromJson<String>(json['htmlHash']),
      filePath: serializer.fromJson<String>(json['filePath']),
      charCount: serializer.fromJson<int>(json['charCount']),
      url: serializer.fromJson<String?>(json['url']),
      platform: serializer.fromJson<String>(json['platform']),
      capturedAt: serializer.fromJson<DateTime>(json['capturedAt']),
      synced: serializer.fromJson<bool>(json['synced']),
      failureCount: serializer.fromJson<int>(json['failureCount']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'eventId': serializer.toJson<String>(eventId),
      'participantId': serializer.toJson<String>(participantId),
      'sessionId': serializer.toJson<String>(sessionId),
      'htmlHash': serializer.toJson<String>(htmlHash),
      'filePath': serializer.toJson<String>(filePath),
      'charCount': serializer.toJson<int>(charCount),
      'url': serializer.toJson<String?>(url),
      'platform': serializer.toJson<String>(platform),
      'capturedAt': serializer.toJson<DateTime>(capturedAt),
      'synced': serializer.toJson<bool>(synced),
      'failureCount': serializer.toJson<int>(failureCount),
    };
  }

  HtmlCapture copyWith(
          {String? id,
          String? eventId,
          String? participantId,
          String? sessionId,
          String? htmlHash,
          String? filePath,
          int? charCount,
          Value<String?> url = const Value.absent(),
          String? platform,
          DateTime? capturedAt,
          bool? synced,
          int? failureCount}) =>
      HtmlCapture(
        id: id ?? this.id,
        eventId: eventId ?? this.eventId,
        participantId: participantId ?? this.participantId,
        sessionId: sessionId ?? this.sessionId,
        htmlHash: htmlHash ?? this.htmlHash,
        filePath: filePath ?? this.filePath,
        charCount: charCount ?? this.charCount,
        url: url.present ? url.value : this.url,
        platform: platform ?? this.platform,
        capturedAt: capturedAt ?? this.capturedAt,
        synced: synced ?? this.synced,
        failureCount: failureCount ?? this.failureCount,
      );
  @override
  String toString() {
    return (StringBuffer('HtmlCapture(')
          ..write('id: $id, ')
          ..write('eventId: $eventId, ')
          ..write('participantId: $participantId, ')
          ..write('sessionId: $sessionId, ')
          ..write('htmlHash: $htmlHash, ')
          ..write('filePath: $filePath, ')
          ..write('charCount: $charCount, ')
          ..write('url: $url, ')
          ..write('platform: $platform, ')
          ..write('capturedAt: $capturedAt, ')
          ..write('synced: $synced, ')
          ..write('failureCount: $failureCount')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      eventId,
      participantId,
      sessionId,
      htmlHash,
      filePath,
      charCount,
      url,
      platform,
      capturedAt,
      synced,
      failureCount);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HtmlCapture &&
          other.id == this.id &&
          other.eventId == this.eventId &&
          other.participantId == this.participantId &&
          other.sessionId == this.sessionId &&
          other.htmlHash == this.htmlHash &&
          other.filePath == this.filePath &&
          other.charCount == this.charCount &&
          other.url == this.url &&
          other.platform == this.platform &&
          other.capturedAt == this.capturedAt &&
          other.synced == this.synced &&
          other.failureCount == this.failureCount);
}

class HtmlCapturesCompanion extends UpdateCompanion<HtmlCapture> {
  final Value<String> id;
  final Value<String> eventId;
  final Value<String> participantId;
  final Value<String> sessionId;
  final Value<String> htmlHash;
  final Value<String> filePath;
  final Value<int> charCount;
  final Value<String?> url;
  final Value<String> platform;
  final Value<DateTime> capturedAt;
  final Value<bool> synced;
  final Value<int> failureCount;
  final Value<int> rowid;
  const HtmlCapturesCompanion({
    this.id = const Value.absent(),
    this.eventId = const Value.absent(),
    this.participantId = const Value.absent(),
    this.sessionId = const Value.absent(),
    this.htmlHash = const Value.absent(),
    this.filePath = const Value.absent(),
    this.charCount = const Value.absent(),
    this.url = const Value.absent(),
    this.platform = const Value.absent(),
    this.capturedAt = const Value.absent(),
    this.synced = const Value.absent(),
    this.failureCount = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HtmlCapturesCompanion.insert({
    required String id,
    required String eventId,
    required String participantId,
    required String sessionId,
    required String htmlHash,
    required String filePath,
    this.charCount = const Value.absent(),
    this.url = const Value.absent(),
    required String platform,
    required DateTime capturedAt,
    this.synced = const Value.absent(),
    this.failureCount = const Value.absent(),
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        eventId = Value(eventId),
        participantId = Value(participantId),
        sessionId = Value(sessionId),
        htmlHash = Value(htmlHash),
        filePath = Value(filePath),
        platform = Value(platform),
        capturedAt = Value(capturedAt);
  static Insertable<HtmlCapture> custom({
    Expression<String>? id,
    Expression<String>? eventId,
    Expression<String>? participantId,
    Expression<String>? sessionId,
    Expression<String>? htmlHash,
    Expression<String>? filePath,
    Expression<int>? charCount,
    Expression<String>? url,
    Expression<String>? platform,
    Expression<DateTime>? capturedAt,
    Expression<bool>? synced,
    Expression<int>? failureCount,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (eventId != null) 'event_id': eventId,
      if (participantId != null) 'participant_id': participantId,
      if (sessionId != null) 'session_id': sessionId,
      if (htmlHash != null) 'html_hash': htmlHash,
      if (filePath != null) 'file_path': filePath,
      if (charCount != null) 'char_count': charCount,
      if (url != null) 'url': url,
      if (platform != null) 'platform': platform,
      if (capturedAt != null) 'captured_at': capturedAt,
      if (synced != null) 'synced': synced,
      if (failureCount != null) 'failure_count': failureCount,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HtmlCapturesCompanion copyWith(
      {Value<String>? id,
      Value<String>? eventId,
      Value<String>? participantId,
      Value<String>? sessionId,
      Value<String>? htmlHash,
      Value<String>? filePath,
      Value<int>? charCount,
      Value<String?>? url,
      Value<String>? platform,
      Value<DateTime>? capturedAt,
      Value<bool>? synced,
      Value<int>? failureCount,
      Value<int>? rowid}) {
    return HtmlCapturesCompanion(
      id: id ?? this.id,
      eventId: eventId ?? this.eventId,
      participantId: participantId ?? this.participantId,
      sessionId: sessionId ?? this.sessionId,
      htmlHash: htmlHash ?? this.htmlHash,
      filePath: filePath ?? this.filePath,
      charCount: charCount ?? this.charCount,
      url: url ?? this.url,
      platform: platform ?? this.platform,
      capturedAt: capturedAt ?? this.capturedAt,
      synced: synced ?? this.synced,
      failureCount: failureCount ?? this.failureCount,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (eventId.present) {
      map['event_id'] = Variable<String>(eventId.value);
    }
    if (participantId.present) {
      map['participant_id'] = Variable<String>(participantId.value);
    }
    if (sessionId.present) {
      map['session_id'] = Variable<String>(sessionId.value);
    }
    if (htmlHash.present) {
      map['html_hash'] = Variable<String>(htmlHash.value);
    }
    if (filePath.present) {
      map['file_path'] = Variable<String>(filePath.value);
    }
    if (charCount.present) {
      map['char_count'] = Variable<int>(charCount.value);
    }
    if (url.present) {
      map['url'] = Variable<String>(url.value);
    }
    if (platform.present) {
      map['platform'] = Variable<String>(platform.value);
    }
    if (capturedAt.present) {
      map['captured_at'] = Variable<DateTime>(capturedAt.value);
    }
    if (synced.present) {
      map['synced'] = Variable<bool>(synced.value);
    }
    if (failureCount.present) {
      map['failure_count'] = Variable<int>(failureCount.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('HtmlCapturesCompanion(')
          ..write('id: $id, ')
          ..write('eventId: $eventId, ')
          ..write('participantId: $participantId, ')
          ..write('sessionId: $sessionId, ')
          ..write('htmlHash: $htmlHash, ')
          ..write('filePath: $filePath, ')
          ..write('charCount: $charCount, ')
          ..write('url: $url, ')
          ..write('platform: $platform, ')
          ..write('capturedAt: $capturedAt, ')
          ..write('synced: $synced, ')
          ..write('failureCount: $failureCount, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $HtmlStatusLogsTable extends HtmlStatusLogs
    with TableInfo<$HtmlStatusLogsTable, HtmlStatusLog> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HtmlStatusLogsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _eventIdMeta =
      const VerificationMeta('eventId');
  @override
  late final GeneratedColumn<String> eventId = GeneratedColumn<String>(
      'event_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _participantIdMeta =
      const VerificationMeta('participantId');
  @override
  late final GeneratedColumn<String> participantId = GeneratedColumn<String>(
      'participant_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _sessionIdMeta =
      const VerificationMeta('sessionId');
  @override
  late final GeneratedColumn<String> sessionId = GeneratedColumn<String>(
      'session_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _htmlChangedMeta =
      const VerificationMeta('htmlChanged');
  @override
  late final GeneratedColumn<bool> htmlChanged = GeneratedColumn<bool>(
      'html_changed', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("html_changed" IN (0, 1))'));
  static const VerificationMeta _htmlCaptureIdMeta =
      const VerificationMeta('htmlCaptureId');
  @override
  late final GeneratedColumn<String> htmlCaptureId = GeneratedColumn<String>(
      'html_capture_id', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _htmlHashMeta =
      const VerificationMeta('htmlHash');
  @override
  late final GeneratedColumn<String> htmlHash = GeneratedColumn<String>(
      'html_hash', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _capturedAtMeta =
      const VerificationMeta('capturedAt');
  @override
  late final GeneratedColumn<DateTime> capturedAt = GeneratedColumn<DateTime>(
      'captured_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _syncedMeta = const VerificationMeta('synced');
  @override
  late final GeneratedColumn<bool> synced = GeneratedColumn<bool>(
      'synced', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("synced" IN (0, 1))'),
      defaultValue: const Constant(false));
  @override
  List<GeneratedColumn> get $columns => [
        id,
        eventId,
        participantId,
        sessionId,
        htmlChanged,
        htmlCaptureId,
        htmlHash,
        capturedAt,
        synced
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'html_status_logs';
  @override
  VerificationContext validateIntegrity(Insertable<HtmlStatusLog> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('event_id')) {
      context.handle(_eventIdMeta,
          eventId.isAcceptableOrUnknown(data['event_id']!, _eventIdMeta));
    } else if (isInserting) {
      context.missing(_eventIdMeta);
    }
    if (data.containsKey('participant_id')) {
      context.handle(
          _participantIdMeta,
          participantId.isAcceptableOrUnknown(
              data['participant_id']!, _participantIdMeta));
    } else if (isInserting) {
      context.missing(_participantIdMeta);
    }
    if (data.containsKey('session_id')) {
      context.handle(_sessionIdMeta,
          sessionId.isAcceptableOrUnknown(data['session_id']!, _sessionIdMeta));
    } else if (isInserting) {
      context.missing(_sessionIdMeta);
    }
    if (data.containsKey('html_changed')) {
      context.handle(
          _htmlChangedMeta,
          htmlChanged.isAcceptableOrUnknown(
              data['html_changed']!, _htmlChangedMeta));
    } else if (isInserting) {
      context.missing(_htmlChangedMeta);
    }
    if (data.containsKey('html_capture_id')) {
      context.handle(
          _htmlCaptureIdMeta,
          htmlCaptureId.isAcceptableOrUnknown(
              data['html_capture_id']!, _htmlCaptureIdMeta));
    }
    if (data.containsKey('html_hash')) {
      context.handle(_htmlHashMeta,
          htmlHash.isAcceptableOrUnknown(data['html_hash']!, _htmlHashMeta));
    } else if (isInserting) {
      context.missing(_htmlHashMeta);
    }
    if (data.containsKey('captured_at')) {
      context.handle(
          _capturedAtMeta,
          capturedAt.isAcceptableOrUnknown(
              data['captured_at']!, _capturedAtMeta));
    } else if (isInserting) {
      context.missing(_capturedAtMeta);
    }
    if (data.containsKey('synced')) {
      context.handle(_syncedMeta,
          synced.isAcceptableOrUnknown(data['synced']!, _syncedMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  HtmlStatusLog map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HtmlStatusLog(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      eventId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}event_id'])!,
      participantId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}participant_id'])!,
      sessionId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}session_id'])!,
      htmlChanged: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}html_changed'])!,
      htmlCaptureId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}html_capture_id']),
      htmlHash: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}html_hash'])!,
      capturedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}captured_at'])!,
      synced: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}synced'])!,
    );
  }

  @override
  $HtmlStatusLogsTable createAlias(String alias) {
    return $HtmlStatusLogsTable(attachedDatabase, alias);
  }
}

class HtmlStatusLog extends DataClass implements Insertable<HtmlStatusLog> {
  final String id;
  final String eventId;
  final String participantId;
  final String sessionId;
  final bool htmlChanged;
  final String? htmlCaptureId;
  final String htmlHash;
  final DateTime capturedAt;
  final bool synced;
  const HtmlStatusLog(
      {required this.id,
      required this.eventId,
      required this.participantId,
      required this.sessionId,
      required this.htmlChanged,
      this.htmlCaptureId,
      required this.htmlHash,
      required this.capturedAt,
      required this.synced});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['event_id'] = Variable<String>(eventId);
    map['participant_id'] = Variable<String>(participantId);
    map['session_id'] = Variable<String>(sessionId);
    map['html_changed'] = Variable<bool>(htmlChanged);
    if (!nullToAbsent || htmlCaptureId != null) {
      map['html_capture_id'] = Variable<String>(htmlCaptureId);
    }
    map['html_hash'] = Variable<String>(htmlHash);
    map['captured_at'] = Variable<DateTime>(capturedAt);
    map['synced'] = Variable<bool>(synced);
    return map;
  }

  HtmlStatusLogsCompanion toCompanion(bool nullToAbsent) {
    return HtmlStatusLogsCompanion(
      id: Value(id),
      eventId: Value(eventId),
      participantId: Value(participantId),
      sessionId: Value(sessionId),
      htmlChanged: Value(htmlChanged),
      htmlCaptureId: htmlCaptureId == null && nullToAbsent
          ? const Value.absent()
          : Value(htmlCaptureId),
      htmlHash: Value(htmlHash),
      capturedAt: Value(capturedAt),
      synced: Value(synced),
    );
  }

  factory HtmlStatusLog.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HtmlStatusLog(
      id: serializer.fromJson<String>(json['id']),
      eventId: serializer.fromJson<String>(json['eventId']),
      participantId: serializer.fromJson<String>(json['participantId']),
      sessionId: serializer.fromJson<String>(json['sessionId']),
      htmlChanged: serializer.fromJson<bool>(json['htmlChanged']),
      htmlCaptureId: serializer.fromJson<String?>(json['htmlCaptureId']),
      htmlHash: serializer.fromJson<String>(json['htmlHash']),
      capturedAt: serializer.fromJson<DateTime>(json['capturedAt']),
      synced: serializer.fromJson<bool>(json['synced']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'eventId': serializer.toJson<String>(eventId),
      'participantId': serializer.toJson<String>(participantId),
      'sessionId': serializer.toJson<String>(sessionId),
      'htmlChanged': serializer.toJson<bool>(htmlChanged),
      'htmlCaptureId': serializer.toJson<String?>(htmlCaptureId),
      'htmlHash': serializer.toJson<String>(htmlHash),
      'capturedAt': serializer.toJson<DateTime>(capturedAt),
      'synced': serializer.toJson<bool>(synced),
    };
  }

  HtmlStatusLog copyWith(
          {String? id,
          String? eventId,
          String? participantId,
          String? sessionId,
          bool? htmlChanged,
          Value<String?> htmlCaptureId = const Value.absent(),
          String? htmlHash,
          DateTime? capturedAt,
          bool? synced}) =>
      HtmlStatusLog(
        id: id ?? this.id,
        eventId: eventId ?? this.eventId,
        participantId: participantId ?? this.participantId,
        sessionId: sessionId ?? this.sessionId,
        htmlChanged: htmlChanged ?? this.htmlChanged,
        htmlCaptureId:
            htmlCaptureId.present ? htmlCaptureId.value : this.htmlCaptureId,
        htmlHash: htmlHash ?? this.htmlHash,
        capturedAt: capturedAt ?? this.capturedAt,
        synced: synced ?? this.synced,
      );
  @override
  String toString() {
    return (StringBuffer('HtmlStatusLog(')
          ..write('id: $id, ')
          ..write('eventId: $eventId, ')
          ..write('participantId: $participantId, ')
          ..write('sessionId: $sessionId, ')
          ..write('htmlChanged: $htmlChanged, ')
          ..write('htmlCaptureId: $htmlCaptureId, ')
          ..write('htmlHash: $htmlHash, ')
          ..write('capturedAt: $capturedAt, ')
          ..write('synced: $synced')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, eventId, participantId, sessionId,
      htmlChanged, htmlCaptureId, htmlHash, capturedAt, synced);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HtmlStatusLog &&
          other.id == this.id &&
          other.eventId == this.eventId &&
          other.participantId == this.participantId &&
          other.sessionId == this.sessionId &&
          other.htmlChanged == this.htmlChanged &&
          other.htmlCaptureId == this.htmlCaptureId &&
          other.htmlHash == this.htmlHash &&
          other.capturedAt == this.capturedAt &&
          other.synced == this.synced);
}

class HtmlStatusLogsCompanion extends UpdateCompanion<HtmlStatusLog> {
  final Value<String> id;
  final Value<String> eventId;
  final Value<String> participantId;
  final Value<String> sessionId;
  final Value<bool> htmlChanged;
  final Value<String?> htmlCaptureId;
  final Value<String> htmlHash;
  final Value<DateTime> capturedAt;
  final Value<bool> synced;
  final Value<int> rowid;
  const HtmlStatusLogsCompanion({
    this.id = const Value.absent(),
    this.eventId = const Value.absent(),
    this.participantId = const Value.absent(),
    this.sessionId = const Value.absent(),
    this.htmlChanged = const Value.absent(),
    this.htmlCaptureId = const Value.absent(),
    this.htmlHash = const Value.absent(),
    this.capturedAt = const Value.absent(),
    this.synced = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HtmlStatusLogsCompanion.insert({
    required String id,
    required String eventId,
    required String participantId,
    required String sessionId,
    required bool htmlChanged,
    this.htmlCaptureId = const Value.absent(),
    required String htmlHash,
    required DateTime capturedAt,
    this.synced = const Value.absent(),
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        eventId = Value(eventId),
        participantId = Value(participantId),
        sessionId = Value(sessionId),
        htmlChanged = Value(htmlChanged),
        htmlHash = Value(htmlHash),
        capturedAt = Value(capturedAt);
  static Insertable<HtmlStatusLog> custom({
    Expression<String>? id,
    Expression<String>? eventId,
    Expression<String>? participantId,
    Expression<String>? sessionId,
    Expression<bool>? htmlChanged,
    Expression<String>? htmlCaptureId,
    Expression<String>? htmlHash,
    Expression<DateTime>? capturedAt,
    Expression<bool>? synced,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (eventId != null) 'event_id': eventId,
      if (participantId != null) 'participant_id': participantId,
      if (sessionId != null) 'session_id': sessionId,
      if (htmlChanged != null) 'html_changed': htmlChanged,
      if (htmlCaptureId != null) 'html_capture_id': htmlCaptureId,
      if (htmlHash != null) 'html_hash': htmlHash,
      if (capturedAt != null) 'captured_at': capturedAt,
      if (synced != null) 'synced': synced,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HtmlStatusLogsCompanion copyWith(
      {Value<String>? id,
      Value<String>? eventId,
      Value<String>? participantId,
      Value<String>? sessionId,
      Value<bool>? htmlChanged,
      Value<String?>? htmlCaptureId,
      Value<String>? htmlHash,
      Value<DateTime>? capturedAt,
      Value<bool>? synced,
      Value<int>? rowid}) {
    return HtmlStatusLogsCompanion(
      id: id ?? this.id,
      eventId: eventId ?? this.eventId,
      participantId: participantId ?? this.participantId,
      sessionId: sessionId ?? this.sessionId,
      htmlChanged: htmlChanged ?? this.htmlChanged,
      htmlCaptureId: htmlCaptureId ?? this.htmlCaptureId,
      htmlHash: htmlHash ?? this.htmlHash,
      capturedAt: capturedAt ?? this.capturedAt,
      synced: synced ?? this.synced,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (eventId.present) {
      map['event_id'] = Variable<String>(eventId.value);
    }
    if (participantId.present) {
      map['participant_id'] = Variable<String>(participantId.value);
    }
    if (sessionId.present) {
      map['session_id'] = Variable<String>(sessionId.value);
    }
    if (htmlChanged.present) {
      map['html_changed'] = Variable<bool>(htmlChanged.value);
    }
    if (htmlCaptureId.present) {
      map['html_capture_id'] = Variable<String>(htmlCaptureId.value);
    }
    if (htmlHash.present) {
      map['html_hash'] = Variable<String>(htmlHash.value);
    }
    if (capturedAt.present) {
      map['captured_at'] = Variable<DateTime>(capturedAt.value);
    }
    if (synced.present) {
      map['synced'] = Variable<bool>(synced.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('HtmlStatusLogsCompanion(')
          ..write('id: $id, ')
          ..write('eventId: $eventId, ')
          ..write('participantId: $participantId, ')
          ..write('sessionId: $sessionId, ')
          ..write('htmlChanged: $htmlChanged, ')
          ..write('htmlCaptureId: $htmlCaptureId, ')
          ..write('htmlHash: $htmlHash, ')
          ..write('capturedAt: $capturedAt, ')
          ..write('synced: $synced, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $EmaResponsesTable extends EmaResponses
    with TableInfo<$EmaResponsesTable, EmaResponse> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $EmaResponsesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _participantIdMeta =
      const VerificationMeta('participantId');
  @override
  late final GeneratedColumn<String> participantId = GeneratedColumn<String>(
      'participant_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _sessionIdMeta =
      const VerificationMeta('sessionId');
  @override
  late final GeneratedColumn<String> sessionId = GeneratedColumn<String>(
      'session_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _responsesMeta =
      const VerificationMeta('responses');
  @override
  late final GeneratedColumn<String> responses = GeneratedColumn<String>(
      'responses', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _startedAtMeta =
      const VerificationMeta('startedAt');
  @override
  late final GeneratedColumn<DateTime> startedAt = GeneratedColumn<DateTime>(
      'started_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _completedAtMeta =
      const VerificationMeta('completedAt');
  @override
  late final GeneratedColumn<DateTime> completedAt = GeneratedColumn<DateTime>(
      'completed_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _selfInitiatedMeta =
      const VerificationMeta('selfInitiated');
  @override
  late final GeneratedColumn<bool> selfInitiated = GeneratedColumn<bool>(
      'self_initiated', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("self_initiated" IN (0, 1))'),
      defaultValue: const Constant(true));
  static const VerificationMeta _syncedMeta = const VerificationMeta('synced');
  @override
  late final GeneratedColumn<bool> synced = GeneratedColumn<bool>(
      'synced', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("synced" IN (0, 1))'),
      defaultValue: const Constant(false));
  @override
  List<GeneratedColumn> get $columns => [
        id,
        participantId,
        sessionId,
        responses,
        startedAt,
        completedAt,
        selfInitiated,
        synced
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ema_responses';
  @override
  VerificationContext validateIntegrity(Insertable<EmaResponse> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('participant_id')) {
      context.handle(
          _participantIdMeta,
          participantId.isAcceptableOrUnknown(
              data['participant_id']!, _participantIdMeta));
    } else if (isInserting) {
      context.missing(_participantIdMeta);
    }
    if (data.containsKey('session_id')) {
      context.handle(_sessionIdMeta,
          sessionId.isAcceptableOrUnknown(data['session_id']!, _sessionIdMeta));
    } else if (isInserting) {
      context.missing(_sessionIdMeta);
    }
    if (data.containsKey('responses')) {
      context.handle(_responsesMeta,
          responses.isAcceptableOrUnknown(data['responses']!, _responsesMeta));
    } else if (isInserting) {
      context.missing(_responsesMeta);
    }
    if (data.containsKey('started_at')) {
      context.handle(_startedAtMeta,
          startedAt.isAcceptableOrUnknown(data['started_at']!, _startedAtMeta));
    } else if (isInserting) {
      context.missing(_startedAtMeta);
    }
    if (data.containsKey('completed_at')) {
      context.handle(
          _completedAtMeta,
          completedAt.isAcceptableOrUnknown(
              data['completed_at']!, _completedAtMeta));
    } else if (isInserting) {
      context.missing(_completedAtMeta);
    }
    if (data.containsKey('self_initiated')) {
      context.handle(
          _selfInitiatedMeta,
          selfInitiated.isAcceptableOrUnknown(
              data['self_initiated']!, _selfInitiatedMeta));
    }
    if (data.containsKey('synced')) {
      context.handle(_syncedMeta,
          synced.isAcceptableOrUnknown(data['synced']!, _syncedMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  EmaResponse map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return EmaResponse(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      participantId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}participant_id'])!,
      sessionId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}session_id'])!,
      responses: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}responses'])!,
      startedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}started_at'])!,
      completedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}completed_at'])!,
      selfInitiated: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}self_initiated'])!,
      synced: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}synced'])!,
    );
  }

  @override
  $EmaResponsesTable createAlias(String alias) {
    return $EmaResponsesTable(attachedDatabase, alias);
  }
}

class EmaResponse extends DataClass implements Insertable<EmaResponse> {
  final String id;
  final String participantId;
  final String sessionId;
  final String responses;
  final DateTime startedAt;
  final DateTime completedAt;
  final bool selfInitiated;
  final bool synced;
  const EmaResponse(
      {required this.id,
      required this.participantId,
      required this.sessionId,
      required this.responses,
      required this.startedAt,
      required this.completedAt,
      required this.selfInitiated,
      required this.synced});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['participant_id'] = Variable<String>(participantId);
    map['session_id'] = Variable<String>(sessionId);
    map['responses'] = Variable<String>(responses);
    map['started_at'] = Variable<DateTime>(startedAt);
    map['completed_at'] = Variable<DateTime>(completedAt);
    map['self_initiated'] = Variable<bool>(selfInitiated);
    map['synced'] = Variable<bool>(synced);
    return map;
  }

  EmaResponsesCompanion toCompanion(bool nullToAbsent) {
    return EmaResponsesCompanion(
      id: Value(id),
      participantId: Value(participantId),
      sessionId: Value(sessionId),
      responses: Value(responses),
      startedAt: Value(startedAt),
      completedAt: Value(completedAt),
      selfInitiated: Value(selfInitiated),
      synced: Value(synced),
    );
  }

  factory EmaResponse.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return EmaResponse(
      id: serializer.fromJson<String>(json['id']),
      participantId: serializer.fromJson<String>(json['participantId']),
      sessionId: serializer.fromJson<String>(json['sessionId']),
      responses: serializer.fromJson<String>(json['responses']),
      startedAt: serializer.fromJson<DateTime>(json['startedAt']),
      completedAt: serializer.fromJson<DateTime>(json['completedAt']),
      selfInitiated: serializer.fromJson<bool>(json['selfInitiated']),
      synced: serializer.fromJson<bool>(json['synced']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'participantId': serializer.toJson<String>(participantId),
      'sessionId': serializer.toJson<String>(sessionId),
      'responses': serializer.toJson<String>(responses),
      'startedAt': serializer.toJson<DateTime>(startedAt),
      'completedAt': serializer.toJson<DateTime>(completedAt),
      'selfInitiated': serializer.toJson<bool>(selfInitiated),
      'synced': serializer.toJson<bool>(synced),
    };
  }

  EmaResponse copyWith(
          {String? id,
          String? participantId,
          String? sessionId,
          String? responses,
          DateTime? startedAt,
          DateTime? completedAt,
          bool? selfInitiated,
          bool? synced}) =>
      EmaResponse(
        id: id ?? this.id,
        participantId: participantId ?? this.participantId,
        sessionId: sessionId ?? this.sessionId,
        responses: responses ?? this.responses,
        startedAt: startedAt ?? this.startedAt,
        completedAt: completedAt ?? this.completedAt,
        selfInitiated: selfInitiated ?? this.selfInitiated,
        synced: synced ?? this.synced,
      );
  @override
  String toString() {
    return (StringBuffer('EmaResponse(')
          ..write('id: $id, ')
          ..write('participantId: $participantId, ')
          ..write('sessionId: $sessionId, ')
          ..write('responses: $responses, ')
          ..write('startedAt: $startedAt, ')
          ..write('completedAt: $completedAt, ')
          ..write('selfInitiated: $selfInitiated, ')
          ..write('synced: $synced')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, participantId, sessionId, responses,
      startedAt, completedAt, selfInitiated, synced);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EmaResponse &&
          other.id == this.id &&
          other.participantId == this.participantId &&
          other.sessionId == this.sessionId &&
          other.responses == this.responses &&
          other.startedAt == this.startedAt &&
          other.completedAt == this.completedAt &&
          other.selfInitiated == this.selfInitiated &&
          other.synced == this.synced);
}

class EmaResponsesCompanion extends UpdateCompanion<EmaResponse> {
  final Value<String> id;
  final Value<String> participantId;
  final Value<String> sessionId;
  final Value<String> responses;
  final Value<DateTime> startedAt;
  final Value<DateTime> completedAt;
  final Value<bool> selfInitiated;
  final Value<bool> synced;
  final Value<int> rowid;
  const EmaResponsesCompanion({
    this.id = const Value.absent(),
    this.participantId = const Value.absent(),
    this.sessionId = const Value.absent(),
    this.responses = const Value.absent(),
    this.startedAt = const Value.absent(),
    this.completedAt = const Value.absent(),
    this.selfInitiated = const Value.absent(),
    this.synced = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  EmaResponsesCompanion.insert({
    required String id,
    required String participantId,
    required String sessionId,
    required String responses,
    required DateTime startedAt,
    required DateTime completedAt,
    this.selfInitiated = const Value.absent(),
    this.synced = const Value.absent(),
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        participantId = Value(participantId),
        sessionId = Value(sessionId),
        responses = Value(responses),
        startedAt = Value(startedAt),
        completedAt = Value(completedAt);
  static Insertable<EmaResponse> custom({
    Expression<String>? id,
    Expression<String>? participantId,
    Expression<String>? sessionId,
    Expression<String>? responses,
    Expression<DateTime>? startedAt,
    Expression<DateTime>? completedAt,
    Expression<bool>? selfInitiated,
    Expression<bool>? synced,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (participantId != null) 'participant_id': participantId,
      if (sessionId != null) 'session_id': sessionId,
      if (responses != null) 'responses': responses,
      if (startedAt != null) 'started_at': startedAt,
      if (completedAt != null) 'completed_at': completedAt,
      if (selfInitiated != null) 'self_initiated': selfInitiated,
      if (synced != null) 'synced': synced,
      if (rowid != null) 'rowid': rowid,
    });
  }

  EmaResponsesCompanion copyWith(
      {Value<String>? id,
      Value<String>? participantId,
      Value<String>? sessionId,
      Value<String>? responses,
      Value<DateTime>? startedAt,
      Value<DateTime>? completedAt,
      Value<bool>? selfInitiated,
      Value<bool>? synced,
      Value<int>? rowid}) {
    return EmaResponsesCompanion(
      id: id ?? this.id,
      participantId: participantId ?? this.participantId,
      sessionId: sessionId ?? this.sessionId,
      responses: responses ?? this.responses,
      startedAt: startedAt ?? this.startedAt,
      completedAt: completedAt ?? this.completedAt,
      selfInitiated: selfInitiated ?? this.selfInitiated,
      synced: synced ?? this.synced,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (participantId.present) {
      map['participant_id'] = Variable<String>(participantId.value);
    }
    if (sessionId.present) {
      map['session_id'] = Variable<String>(sessionId.value);
    }
    if (responses.present) {
      map['responses'] = Variable<String>(responses.value);
    }
    if (startedAt.present) {
      map['started_at'] = Variable<DateTime>(startedAt.value);
    }
    if (completedAt.present) {
      map['completed_at'] = Variable<DateTime>(completedAt.value);
    }
    if (selfInitiated.present) {
      map['self_initiated'] = Variable<bool>(selfInitiated.value);
    }
    if (synced.present) {
      map['synced'] = Variable<bool>(synced.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('EmaResponsesCompanion(')
          ..write('id: $id, ')
          ..write('participantId: $participantId, ')
          ..write('sessionId: $sessionId, ')
          ..write('responses: $responses, ')
          ..write('startedAt: $startedAt, ')
          ..write('completedAt: $completedAt, ')
          ..write('selfInitiated: $selfInitiated, ')
          ..write('synced: $synced, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalSafetyAlertsTable extends LocalSafetyAlerts
    with TableInfo<$LocalSafetyAlertsTable, LocalSafetyAlert> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalSafetyAlertsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _participantIdMeta =
      const VerificationMeta('participantId');
  @override
  late final GeneratedColumn<String> participantId = GeneratedColumn<String>(
      'participant_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _sessionIdMeta =
      const VerificationMeta('sessionId');
  @override
  late final GeneratedColumn<String> sessionId = GeneratedColumn<String>(
      'session_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _alertTypeMeta =
      const VerificationMeta('alertType');
  @override
  late final GeneratedColumn<String> alertType = GeneratedColumn<String>(
      'alert_type', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _responsesMeta =
      const VerificationMeta('responses');
  @override
  late final GeneratedColumn<String> responses = GeneratedColumn<String>(
      'responses', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _triggerQuestionMeta =
      const VerificationMeta('triggerQuestion');
  @override
  late final GeneratedColumn<String> triggerQuestion = GeneratedColumn<String>(
      'trigger_question', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _confirmationNumberMeta =
      const VerificationMeta('confirmationNumber');
  @override
  late final GeneratedColumn<int> confirmationNumber = GeneratedColumn<int>(
      'confirmation_number', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _syncedMeta = const VerificationMeta('synced');
  @override
  late final GeneratedColumn<bool> synced = GeneratedColumn<bool>(
      'synced', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("synced" IN (0, 1))'),
      defaultValue: const Constant(false));
  @override
  List<GeneratedColumn> get $columns => [
        id,
        participantId,
        sessionId,
        alertType,
        responses,
        triggerQuestion,
        confirmationNumber,
        createdAt,
        synced
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_safety_alerts';
  @override
  VerificationContext validateIntegrity(Insertable<LocalSafetyAlert> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('participant_id')) {
      context.handle(
          _participantIdMeta,
          participantId.isAcceptableOrUnknown(
              data['participant_id']!, _participantIdMeta));
    } else if (isInserting) {
      context.missing(_participantIdMeta);
    }
    if (data.containsKey('session_id')) {
      context.handle(_sessionIdMeta,
          sessionId.isAcceptableOrUnknown(data['session_id']!, _sessionIdMeta));
    } else if (isInserting) {
      context.missing(_sessionIdMeta);
    }
    if (data.containsKey('alert_type')) {
      context.handle(_alertTypeMeta,
          alertType.isAcceptableOrUnknown(data['alert_type']!, _alertTypeMeta));
    } else if (isInserting) {
      context.missing(_alertTypeMeta);
    }
    if (data.containsKey('responses')) {
      context.handle(_responsesMeta,
          responses.isAcceptableOrUnknown(data['responses']!, _responsesMeta));
    } else if (isInserting) {
      context.missing(_responsesMeta);
    }
    if (data.containsKey('trigger_question')) {
      context.handle(
          _triggerQuestionMeta,
          triggerQuestion.isAcceptableOrUnknown(
              data['trigger_question']!, _triggerQuestionMeta));
    }
    if (data.containsKey('confirmation_number')) {
      context.handle(
          _confirmationNumberMeta,
          confirmationNumber.isAcceptableOrUnknown(
              data['confirmation_number']!, _confirmationNumberMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('synced')) {
      context.handle(_syncedMeta,
          synced.isAcceptableOrUnknown(data['synced']!, _syncedMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LocalSafetyAlert map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalSafetyAlert(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      participantId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}participant_id'])!,
      sessionId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}session_id'])!,
      alertType: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}alert_type'])!,
      responses: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}responses'])!,
      triggerQuestion: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}trigger_question']),
      confirmationNumber: attachedDatabase.typeMapping.read(
          DriftSqlType.int, data['${effectivePrefix}confirmation_number']),
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      synced: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}synced'])!,
    );
  }

  @override
  $LocalSafetyAlertsTable createAlias(String alias) {
    return $LocalSafetyAlertsTable(attachedDatabase, alias);
  }
}

class LocalSafetyAlert extends DataClass
    implements Insertable<LocalSafetyAlert> {
  final String id;
  final String participantId;
  final String sessionId;
  final String alertType;
  final String responses;
  final String? triggerQuestion;
  final int? confirmationNumber;
  final DateTime createdAt;
  final bool synced;
  const LocalSafetyAlert(
      {required this.id,
      required this.participantId,
      required this.sessionId,
      required this.alertType,
      required this.responses,
      this.triggerQuestion,
      this.confirmationNumber,
      required this.createdAt,
      required this.synced});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['participant_id'] = Variable<String>(participantId);
    map['session_id'] = Variable<String>(sessionId);
    map['alert_type'] = Variable<String>(alertType);
    map['responses'] = Variable<String>(responses);
    if (!nullToAbsent || triggerQuestion != null) {
      map['trigger_question'] = Variable<String>(triggerQuestion);
    }
    if (!nullToAbsent || confirmationNumber != null) {
      map['confirmation_number'] = Variable<int>(confirmationNumber);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['synced'] = Variable<bool>(synced);
    return map;
  }

  LocalSafetyAlertsCompanion toCompanion(bool nullToAbsent) {
    return LocalSafetyAlertsCompanion(
      id: Value(id),
      participantId: Value(participantId),
      sessionId: Value(sessionId),
      alertType: Value(alertType),
      responses: Value(responses),
      triggerQuestion: triggerQuestion == null && nullToAbsent
          ? const Value.absent()
          : Value(triggerQuestion),
      confirmationNumber: confirmationNumber == null && nullToAbsent
          ? const Value.absent()
          : Value(confirmationNumber),
      createdAt: Value(createdAt),
      synced: Value(synced),
    );
  }

  factory LocalSafetyAlert.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalSafetyAlert(
      id: serializer.fromJson<String>(json['id']),
      participantId: serializer.fromJson<String>(json['participantId']),
      sessionId: serializer.fromJson<String>(json['sessionId']),
      alertType: serializer.fromJson<String>(json['alertType']),
      responses: serializer.fromJson<String>(json['responses']),
      triggerQuestion: serializer.fromJson<String?>(json['triggerQuestion']),
      confirmationNumber: serializer.fromJson<int?>(json['confirmationNumber']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      synced: serializer.fromJson<bool>(json['synced']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'participantId': serializer.toJson<String>(participantId),
      'sessionId': serializer.toJson<String>(sessionId),
      'alertType': serializer.toJson<String>(alertType),
      'responses': serializer.toJson<String>(responses),
      'triggerQuestion': serializer.toJson<String?>(triggerQuestion),
      'confirmationNumber': serializer.toJson<int?>(confirmationNumber),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'synced': serializer.toJson<bool>(synced),
    };
  }

  LocalSafetyAlert copyWith(
          {String? id,
          String? participantId,
          String? sessionId,
          String? alertType,
          String? responses,
          Value<String?> triggerQuestion = const Value.absent(),
          Value<int?> confirmationNumber = const Value.absent(),
          DateTime? createdAt,
          bool? synced}) =>
      LocalSafetyAlert(
        id: id ?? this.id,
        participantId: participantId ?? this.participantId,
        sessionId: sessionId ?? this.sessionId,
        alertType: alertType ?? this.alertType,
        responses: responses ?? this.responses,
        triggerQuestion: triggerQuestion.present
            ? triggerQuestion.value
            : this.triggerQuestion,
        confirmationNumber: confirmationNumber.present
            ? confirmationNumber.value
            : this.confirmationNumber,
        createdAt: createdAt ?? this.createdAt,
        synced: synced ?? this.synced,
      );
  @override
  String toString() {
    return (StringBuffer('LocalSafetyAlert(')
          ..write('id: $id, ')
          ..write('participantId: $participantId, ')
          ..write('sessionId: $sessionId, ')
          ..write('alertType: $alertType, ')
          ..write('responses: $responses, ')
          ..write('triggerQuestion: $triggerQuestion, ')
          ..write('confirmationNumber: $confirmationNumber, ')
          ..write('createdAt: $createdAt, ')
          ..write('synced: $synced')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, participantId, sessionId, alertType,
      responses, triggerQuestion, confirmationNumber, createdAt, synced);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalSafetyAlert &&
          other.id == this.id &&
          other.participantId == this.participantId &&
          other.sessionId == this.sessionId &&
          other.alertType == this.alertType &&
          other.responses == this.responses &&
          other.triggerQuestion == this.triggerQuestion &&
          other.confirmationNumber == this.confirmationNumber &&
          other.createdAt == this.createdAt &&
          other.synced == this.synced);
}

class LocalSafetyAlertsCompanion extends UpdateCompanion<LocalSafetyAlert> {
  final Value<String> id;
  final Value<String> participantId;
  final Value<String> sessionId;
  final Value<String> alertType;
  final Value<String> responses;
  final Value<String?> triggerQuestion;
  final Value<int?> confirmationNumber;
  final Value<DateTime> createdAt;
  final Value<bool> synced;
  final Value<int> rowid;
  const LocalSafetyAlertsCompanion({
    this.id = const Value.absent(),
    this.participantId = const Value.absent(),
    this.sessionId = const Value.absent(),
    this.alertType = const Value.absent(),
    this.responses = const Value.absent(),
    this.triggerQuestion = const Value.absent(),
    this.confirmationNumber = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.synced = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalSafetyAlertsCompanion.insert({
    required String id,
    required String participantId,
    required String sessionId,
    required String alertType,
    required String responses,
    this.triggerQuestion = const Value.absent(),
    this.confirmationNumber = const Value.absent(),
    required DateTime createdAt,
    this.synced = const Value.absent(),
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        participantId = Value(participantId),
        sessionId = Value(sessionId),
        alertType = Value(alertType),
        responses = Value(responses),
        createdAt = Value(createdAt);
  static Insertable<LocalSafetyAlert> custom({
    Expression<String>? id,
    Expression<String>? participantId,
    Expression<String>? sessionId,
    Expression<String>? alertType,
    Expression<String>? responses,
    Expression<String>? triggerQuestion,
    Expression<int>? confirmationNumber,
    Expression<DateTime>? createdAt,
    Expression<bool>? synced,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (participantId != null) 'participant_id': participantId,
      if (sessionId != null) 'session_id': sessionId,
      if (alertType != null) 'alert_type': alertType,
      if (responses != null) 'responses': responses,
      if (triggerQuestion != null) 'trigger_question': triggerQuestion,
      if (confirmationNumber != null) 'confirmation_number': confirmationNumber,
      if (createdAt != null) 'created_at': createdAt,
      if (synced != null) 'synced': synced,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalSafetyAlertsCompanion copyWith(
      {Value<String>? id,
      Value<String>? participantId,
      Value<String>? sessionId,
      Value<String>? alertType,
      Value<String>? responses,
      Value<String?>? triggerQuestion,
      Value<int?>? confirmationNumber,
      Value<DateTime>? createdAt,
      Value<bool>? synced,
      Value<int>? rowid}) {
    return LocalSafetyAlertsCompanion(
      id: id ?? this.id,
      participantId: participantId ?? this.participantId,
      sessionId: sessionId ?? this.sessionId,
      alertType: alertType ?? this.alertType,
      responses: responses ?? this.responses,
      triggerQuestion: triggerQuestion ?? this.triggerQuestion,
      confirmationNumber: confirmationNumber ?? this.confirmationNumber,
      createdAt: createdAt ?? this.createdAt,
      synced: synced ?? this.synced,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (participantId.present) {
      map['participant_id'] = Variable<String>(participantId.value);
    }
    if (sessionId.present) {
      map['session_id'] = Variable<String>(sessionId.value);
    }
    if (alertType.present) {
      map['alert_type'] = Variable<String>(alertType.value);
    }
    if (responses.present) {
      map['responses'] = Variable<String>(responses.value);
    }
    if (triggerQuestion.present) {
      map['trigger_question'] = Variable<String>(triggerQuestion.value);
    }
    if (confirmationNumber.present) {
      map['confirmation_number'] = Variable<int>(confirmationNumber.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (synced.present) {
      map['synced'] = Variable<bool>(synced.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalSafetyAlertsCompanion(')
          ..write('id: $id, ')
          ..write('participantId: $participantId, ')
          ..write('sessionId: $sessionId, ')
          ..write('alertType: $alertType, ')
          ..write('responses: $responses, ')
          ..write('triggerQuestion: $triggerQuestion, ')
          ..write('confirmationNumber: $confirmationNumber, ')
          ..write('createdAt: $createdAt, ')
          ..write('synced: $synced, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  late final $EventsTable events = $EventsTable(this);
  late final $SessionsTable sessions = $SessionsTable(this);
  late final $OcrResultsTable ocrResults = $OcrResultsTable(this);
  late final $HtmlCapturesTable htmlCaptures = $HtmlCapturesTable(this);
  late final $HtmlStatusLogsTable htmlStatusLogs = $HtmlStatusLogsTable(this);
  late final $EmaResponsesTable emaResponses = $EmaResponsesTable(this);
  late final $LocalSafetyAlertsTable localSafetyAlerts =
      $LocalSafetyAlertsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
        events,
        sessions,
        ocrResults,
        htmlCaptures,
        htmlStatusLogs,
        emaResponses,
        localSafetyAlerts
      ];
}
