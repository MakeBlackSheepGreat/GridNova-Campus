part of 'vault.dart';

extension VaultTransferPart on Vault {
  String? exportPlaintextText() {
    final doc = _document;
    if (doc == null) return null;
    return const JsonEncoder.withIndent('  ').convert(doc.toJson());
  }

  Future<bool> exportPlaintext(String targetPath) async {
    final text = exportPlaintextText();
    if (text == null) return false;
    try {
      await File(targetPath).writeAsString(text, flush: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 导入明文备份（覆盖当前数据）。
  ///
  /// 导入后会用**本机设备密钥**重新加密，因此这份数据从此绑定到本机。
  Future<bool> importPlaintext(String sourcePath) async {
    try {
      return await importPlaintextText(await File(sourcePath).readAsString());
    } catch (_) {
      return false;
    }
  }

  /// 从明文 JSON 文本导入（覆盖当前数据）。
  ///
  /// 走这条路径的是「用户从系统文件选择器挑了一个备份」——Android 上
  /// 那是个 content:// URI，拿不到真实路径，只能先读成字符串。
  Future<bool> importPlaintextText(String text) {
    return _serializeImport(() async {
      VaultDocument? original;
      VaultDocument? incoming;
      try {
        incoming = VaultDocument.parseBackup(text);
        // Device-specific calendar integration requires fresh consent on restore.
        incoming.settings = incoming.settings.copyWith(
          calendarExportEnabled: false,
        );
        if (_key == null) {
          final raw = await keyStore.ensure();
          _key = _crypto.keyFromRaw(raw);
        }
        // 等密钥准备完再取回滚基准，避免异步等待期间文档已切换时
        // 把旧文档写回当前保险库。
        original = _document;
        _document = incoming;
        await _persist();
        if (!identical(_document, incoming)) return false;
        _state = VaultState.unlocked;
        _emit();
        return true;
      } catch (_) {
        if (incoming != null && identical(_document, incoming)) {
          _document = original;
        }
        return false;
      }
    });
  }

  Future<Uint8List?> exportMigrationBytes(String password) async {
    if (password.length < 12) {
      throw ArgumentError('迁移口令至少需要 12 个字符');
    }
    final doc = _document;
    if (doc == null) return null;
    final portable = VaultDocument.fromJson(doc.toJson());
    portable.campus = const CampusAccount();
    portable.settings = portable.settings.copyWith(
      calendarExportEnabled: false,
      clearCalendarIntegration: true,
    );
    final key = await _crypto.deriveKey(
      password,
      params: CryptoParams.password,
    );
    try {
      final payload = await _crypto.sealString(
        jsonEncode(portable.toJson()),
        key,
      );
      return VaultFormat.encode(payload);
    } finally {
      key.wipe();
    }
  }

  Future<VaultDocument?> previewMigrationBytes(
    Uint8List bytes,
    String password,
  ) async {
    if (password.length < 12) return null;
    try {
      final payload = VaultFormat.decode(bytes);
      if (payload.params.kdf != KdfAlgorithm.pbkdf2Sha256 ||
          payload.params.iterations < CryptoParams.password.iterations ||
          payload.params.iterations > 1000000 ||
          payload.salt.length < 16 ||
          payload.nonce.length != 12 ||
          payload.mac.length != 16) {
        return null;
      }
      final key = await _crypto.deriveKey(
        password,
        salt: payload.salt,
        params: payload.params,
      );
      try {
        final clear = await _crypto.unseal(payload, key);
        final text = utf8.decode(clear);
        final incoming = VaultDocument.parseBackup(text);
        if (incoming.campus.hasSession || incoming.campus.hasPhone) return null;
        return incoming;
      } finally {
        key.wipe();
      }
    } catch (_) {
      return null;
    }
  }

  Future<bool> importMigrationBytes(Uint8List bytes, String password) async {
    final incoming = await previewMigrationBytes(bytes, password);
    if (incoming == null) return false;
    return _serializeImport(() async {
      VaultDocument? original;
      try {
        original = _document;
        // Keep the destination device's own authenticated session. Credentials
        // are deliberately excluded from migration packages.
        incoming.campus = original?.campus ?? const CampusAccount();
        incoming.settings = incoming.settings.copyWith(
          calendarExportEnabled: false,
          clearCalendarIntegration: true,
        );
        _document = incoming;
        await _persist();
        if (!identical(_document, incoming)) return false;
        _state = VaultState.unlocked;
        _emit();
        return true;
      } catch (_) {
        if (identical(_document, incoming)) _document = original;
        return false;
      }
    });
  }

  /// 导出加密文件（只在本机可解）。
  Future<bool> exportSealed(String targetPath) async {
    try {
      await _waitForImports();
      final pendingWrite = _pendingWrite;
      if (pendingWrite != null) await pendingWrite;
      if (!await exists()) return false;
      await _file.copy(targetPath);
      return true;
    } catch (_) {
      return false;
    }
  }
}
