import 'src/config.dart';
import 'src/dio_client.dart';

export 'src/config.dart';
export 'src/dio_client.dart';

/// Factory for creating the network client from config. Single plug point for the app.
class NetworkModule {
  NetworkModule._();

  /// Creates a [DioClient] configured with the given [config].
  static DioClient create(NetworkModuleConfig config) => DioClient(config);
}
