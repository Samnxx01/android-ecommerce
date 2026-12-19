import 'package:app/core/network/bearer_session.dart';
import 'package:app/features/admin/data/admin_repository_impl.dart';
import 'package:app/features/admin/domain/admin.dart';
import 'package:app/features/admin/presentation/admin_view_model.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Dio client;
  late AdminRepositoryImpl repository;
  late List<RequestOptions> requests;
  int status = 200;
  setUp(() {
    requests = [];
    status = 200;
    client = Dio(BaseOptions(baseUrl: 'https://example.org'));
    client.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request);
          final response = Response<dynamic>(
            requestOptions: request,
            statusCode: status,
            data: {
              'usuario': {
                'nombre': 'Ada',
                'correo': 'a@example.org',
                'token': 'secret',
                'password': 'password',
              },
              'data': [
                {'nombre': 'Brocha', 'sku': 'A15', 'precio': 0},
                {'nombre': 'Labial', 'sku': 'L35'},
              ],
            },
          );
          if (status == 200) {
            handler.resolve(response);
          } else {
            handler.reject(
              DioException(requestOptions: request, response: response),
            );
          }
        },
      ),
    );
    repository = AdminRepositoryImpl(
      client,
      BearerSession()..start('test-token'),
    );
  });
  tearDown(() => client.close(force: true));

  test(
    'profile uses the authenticated endpoint and only allowed fields',
    () async {
      final entry = await repository.profile();
      expect(entry.title, 'Ada');
      expect(entry.values, {'Correo': 'a@example.org'});
      expect(requests.single.path, '/api/registro/sesion/actual');
      expect(requests.single.headers['Authorization'], 'Bearer test-token');
      expect(requests.single.followRedirects, isFalse);
    },
  );

  test(
    'a denied refresh clears products and only 401 expires the session',
    () async {
      var expired = false;
      final vm = AdminViewModel(
        repository,
        AdminModule.products,
        () => expired = true,
      );
      addTearDown(vm.dispose);
      await vm.load();
      vm.search('a15');
      expect(vm.visible!.single.values['Precio'], '0');
      status = 403;
      await vm.load();
      expect(vm.failure, AdminFailure.denied);
      expect(vm.visible, isNull);
      expect(expired, isFalse);
      status = 401;
      await vm.load();
      expect(expired, isTrue);
    },
  );
}
