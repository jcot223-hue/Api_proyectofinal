import 'dart:convert';
import 'dart:io';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:path/path.dart' as path;
import 'package:crypto/crypto.dart';

// Crear carpeta /data si no existe
Future<void> _ensureDataFolder() async {
  final dir = Directory(path.join(Directory.current.path, 'data'));
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
}

// Leer JSON (si no existe, se crea vacío)
Future<Map<String, dynamic>> _readJson(String fileName) async {
  await _ensureDataFolder();
  final filePath = path.join(Directory.current.path, 'data', fileName);
  final file = File(filePath);

  if (!await file.exists()) {
    await file.writeAsString(jsonEncode({}));
    return {};
  }

  final content = await file.readAsString();
  return content.trim().isEmpty ? {} : jsonDecode(content);
}

// Escribir JSON
Future<void> _writeJson(String fileName, Map<String, dynamic> data) async {
  await _ensureDataFolder();
  final filePath = path.join(Directory.current.path, 'data', fileName);
  final file = File(filePath);
  await file.writeAsString(jsonEncode(data));
}

// Generar ID único
String generateId() {
  return DateTime.now().millisecondsSinceEpoch.toString();
}

// Validar email
bool isValidEmail(String email) {
  return RegExp(r'^[^@]+@[^@]+\.[^@]+$').hasMatch(email);
}

// Agregar CORS
Response addCors(Response response) {
  return response.change(headers: {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, DELETE, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type',
  });
}

void main() async {
  await _ensureDataFolder();
  // Inicializar archivos JSON al inicio para asegurar que existan
  await _readJson('users.json');
  await _readJson('reports.json');
  
  final router = Router();

  // Preflight
  router.add('OPTIONS', '/<path|[^]*>', (Request req) {
    return addCors(Response.ok(""));
  });

  router.get('/', (Request req) {
    return addCors(Response.ok("API funcionando"));
  });

  // ----------- REGISTRO ---------------
  router.post('/users/register', (Request req) async {
    final body = await req.readAsString();
    final data = jsonDecode(body);
    final users = await _readJson('users.json');

    final email = data['correo'];

    if (users.containsKey(email)) {
      return addCors(Response(400, body: jsonEncode({'error': 'Usuario ya existe'})));
    }

    if (!isValidEmail(email) || (data['pass'] as String).length < 6) {
      return addCors(Response(400, body: jsonEncode({'error': 'Datos inválidos'})));
    }

    users[email] = {
      'nombre': data['nombre'],
      'apellido': data['apellido'],
      'correo': data['correo'],
      'telefono': data['telefono'],
      'pass': sha256.convert(utf8.encode(data['pass'])).toString(),
    };

    await _writeJson('users.json', users);

    return addCors(Response.ok(jsonEncode({'message': 'Usuario registrado'})));
  });

  // ----------- LOGIN ---------------
  router.post('/users/login', (Request req) async {
    final body = await req.readAsString();
    final data = jsonDecode(body);

    final users = await _readJson('users.json');
    final email = data['correo'];

    if (users.containsKey(email) &&
        users[email]['pass'] ==
            sha256.convert(utf8.encode(data['pass'])).toString()) {
      // Crear una copia sin la contraseña para devolver
      final userData = Map<String, dynamic>.from(users[email]);
      userData.remove('pass');
      return addCors(Response.ok(jsonEncode(userData)));
    }

    return addCors(Response(401, body: jsonEncode({'error': 'Credenciales incorrectas'})));
  });

  // ----------- REPORTES ---------------
  router.get('/reports', (Request req) async {
    final reports = await _readJson('reports.json');
    return addCors(Response.ok(jsonEncode(reports.values.toList())));
  });

  router.post('/reports', (Request req) async {
    final body = await req.readAsString();
    final data = jsonDecode(body);

    final reports = await _readJson('reports.json');

    final id = generateId();

    reports[id] = {
      'id': id,
      'nombre': data['nombre'],
      'ubicacion': data['ubicacion'],
      'descripcion': data['descripcion'],
      'imagen': null,
      'fecha': data['fecha'],
    };

    await _writeJson('reports.json', reports);

    return addCors(Response.ok(jsonEncode({'message': 'Reporte agregado'})));
  });

  router.delete('/reports/<id>', (Request req, String id) async {
    final reports = await _readJson('reports.json');

    if (!reports.containsKey(id)) {
      return addCors(Response(404, body: jsonEncode({'error': 'Reporte no existe'})));
    }

    reports.remove(id);
    await _writeJson('reports.json', reports);

    return addCors(Response.ok(jsonEncode({'message': 'Reporte eliminado'})));
  });

  // SERVER
  final handler = const Pipeline()
      .addMiddleware((innerHandler) => (req) async {
            final resp = await innerHandler(req);
            return addCors(resp);
          })
      .addHandler(router);

  final server = await shelf_io.serve(handler, 'localhost', 8080);
  print('Servidor corriendo en http://localhost:8080');
}