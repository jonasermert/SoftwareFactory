import 'dart:io';
import '../lib/operator.dart';

Future<void> main(List<String> args) async {
  try {
    exitCode = await Operator().dispatch(args);
  } on ArgumentError catch (error) {
    stderr.writeln(error.message);
    exitCode = 64;
  } on Exception catch (error) {
    stderr.writeln(error);
    exitCode = 1;
  }
}
