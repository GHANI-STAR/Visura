import 'dart:convert';
import 'package:http/http.dart' as http;

class ApiService {
  // Sesuaikan URL ini (Contoh menggunakan Android Emulator)
  static const String baseUrl = "http://192.168.1.8:8000";

  // 1. Mengambil data member (GET /members)
  static Future<List<dynamic>> getMembers() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/members'));
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        throw Exception("Gagal memuat data member");
      }
    } catch (e) {
      print("Error GET: $e");
      return [];
    }
  }

  // 2. Menambahkan member baru (POST /members)
  static Future<bool> addMember(Map<String, dynamic> memberData) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/members'),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode(memberData),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        print("Berhasil menambah member!");
        return true;
      } else {
        print("Gagal: ${response.body}");
        return false;
      }
    } catch (e) {
      print("Error POST: $e");
      return false;
    }
  }
}