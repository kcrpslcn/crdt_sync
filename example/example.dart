import 'dart:convert';
import 'dart:io';

import 'package:crdt/map_crdt.dart';
import 'package:crdt_sync/crdt_sync.dart';
import 'package:crdt_sync/crdt_sync_server.dart';
import 'package:uuid/uuid.dart';

/// This example implements a simple CLI chat app.
///
/// Note how the app doesn't need to be online before you can start typing.
/// A background process will continuously attempt to establish a connection,
/// and automatically sync all of the outstanding messages when it succeeds.
Future<void> main(List<String> args) async {
  final crdt = MapCrdt(['chat']);

  crdtSyncLog.i('Welcome to CRDT Chat.');
  stdout.write('Your name: ');
  final author = stdin.readLineSync()?.trim();

  crdtSyncLog.i('Hi $author. Type anything to send a message.');

  late String remoteAuthor;
  if (args.isEmpty) {
    // ignore: unawaited_futures
    listen(
      (_) => crdt,
      8080,
      handshakeDataBuilder: (_, __) => {'name': author},
      onConnecting: (request) => crdtSyncLog.i(
          'Incoming connection from ${request.connectionInfo?.remoteAddress.address}'),
      onConnect: (crdtSync, peerData) {
        remoteAuthor = (peerData as Map)['name'];
        crdtSyncLog.i('Client joined: $remoteAuthor');
      },
      onDisconnect: (peerId, code, reason) =>
          crdtSyncLog.i('Client left: $remoteAuthor'),
      // verbose: true,
    );
  } else {
    // ignore: unawaited_futures
    CrdtSyncClient(
      crdt,
      Uri.parse('ws://${args.first}'),
      handshakeDataBuilder: () => {'name': author},
      onConnecting: () => crdtSyncLog.i('Connecting…'),
      onConnect: (nodeId, info) {
        remoteAuthor = (info as Map)['name'];
        crdtSyncLog.i('Connected to $remoteAuthor');
      },
      onDisconnect: (nodeId, code, reason) =>
          crdtSyncLog.i('Disconnected from $remoteAuthor ($code $reason)'),
      // verbose: true,
      // ignore: unawaited_futures
    ).connect();
  }

  crdt.onTablesChanged.listen(
    (e) {
      final records = crdt.getChangeset(modifiedOn: e.hlc)['chat']!;
      for (final record in records) {
        final message = record['value'] as Map<String, dynamic>;
        crdtSyncLog.i('[${message['author']}] ${message['line']}');
      }
    },
  );

  // Can't use stdin.readLineSync() since it blocks the entire application
  stdin.transform(utf8.decoder).transform(const LineSplitter()).listen((line) =>
      crdt.put('chat', Uuid().v4(), {'author': author, 'line': line}));
}
