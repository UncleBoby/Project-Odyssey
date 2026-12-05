import 'dart:math';

import 'package:uuid/uuid.dart';

const _uuid = Uuid();
final _random = Random();

String newId() => _uuid.v4();

/// Android notification ids are 32-bit ints.
int newNotificationId() => _random.nextInt(1 << 31);
