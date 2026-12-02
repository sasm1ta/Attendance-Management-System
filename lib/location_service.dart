
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class LocationService {
  static Future<String> getAddress(
      double latitude,
      double longitude,
      ) async {
    try {
      final url = Uri.https(
        'nominatim.openstreetmap.org',
        '/reverse',
        {
          'format': 'jsonv2',
          'lat': latitude.toString(),
          'lon': longitude.toString(),
          'zoom': '16',
          'addressdetails': '1',
        },
      );

      final response = await http.get(
        url,
        headers: {
          'Accept': 'application/json',
          if (!kIsWeb) 'User-Agent': 'AttendanceManagementApp/1.0',
        },
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        return 'Address unavailable';
      }

      final data = jsonDecode(response.body);

      final address = data['display_name'];

      if (address == null || address.toString().isEmpty) {
        return 'Address unavailable';
      }

      return address.toString();
    } catch (e) {
      return 'Address unavailable';
    }
  }
}
