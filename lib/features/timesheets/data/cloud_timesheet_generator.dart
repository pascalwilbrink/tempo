import 'package:cloud_functions/cloud_functions.dart';

import '../domain/timesheet_file.dart';
import '../domain/timesheet_generator.dart';

/// Calls the `generateTimesheet` Cloud Function (`functions/`), which fills
/// the private template and stores the result in the archive.
class CloudTimesheetGenerator implements TimesheetGenerator {
  CloudTimesheetGenerator({required FirebaseFunctions functions})
    : _functions = functions;

  /// Region the functions are deployed in (`functions/src/config.ts`).
  static const region = 'europe-west4';

  final FirebaseFunctions _functions;

  @override
  Future<GeneratedTimesheet> generate({
    required DateTime month,
    required String assignmentId,
  }) async {
    try {
      final result = await _functions
          .httpsCallable(
            'generateTimesheet',
            options: HttpsCallableOptions(timeout: const Duration(seconds: 70)),
          )
          .call<Map<Object?, Object?>>({
            'month': monthKey(month),
            'assignmentId': assignmentId,
          });
      final data = result.data;
      return GeneratedTimesheet(
        fileId: data['fileId']! as String,
        fileName: data['fileName']! as String,
        storagePath: data['storagePath']! as String,
      );
    } on FirebaseFunctionsException catch (error) {
      // Signed in, so "unauthenticated" means App Check rejected the call.
      throw TimesheetGenerationException(
        error.code == 'unauthenticated'
            ? 'Tempo could not verify this app (App Check). Reload the page '
                  'and try again.'
            : error.message ??
                  'Generating the timesheet failed (${error.code}).',
      );
    }
  }
}
