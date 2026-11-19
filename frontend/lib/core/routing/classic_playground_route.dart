const classicPlaygroundPath = '/classic-playground';

String classicPlaygroundReturnTo(String path) => Uri(
  path: path,
  queryParameters: {'next': classicPlaygroundPath},
).toString();

bool returnsToClassicPlayground(Uri uri) =>
    uri.queryParameters['next'] == classicPlaygroundPath;

String keepClassicPlaygroundReturn(String path, Uri from) =>
    returnsToClassicPlayground(from) ? classicPlaygroundReturnTo(path) : path;
