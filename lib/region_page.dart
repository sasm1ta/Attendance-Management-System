import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RegionPage extends StatefulWidget {
  const RegionPage({super.key});

  @override
  State<RegionPage> createState() => _RegionPageState();
}

class _RegionPageState extends State<RegionPage> {
  final TextEditingController siteNameController =
  TextEditingController();

  final MapController mapController = MapController();

  LatLng? firstCorner;
  LatLng? secondCorner;

  List<Map<String, dynamic>> sites = [];
  int? selectedSiteIndex;

  bool isSaving = false;

  static const Color navy = Color(0xFF24143D);
  static const Color purple = Color(0xFF7651D6);
  static const Color background = Color(0xFFF7F4FC);
  static const Color green = Color(0xFF159B75);

  @override
  void initState() {
    super.initState();
    loadSites();
  }

  @override
  void dispose() {
    siteNameController.dispose();
    mapController.dispose();
    super.dispose();
  }

  Future<void> loadSites() async {
    final prefs = await SharedPreferences.getInstance();

    final savedSites = prefs.getString('project_sites');

    if (savedSites != null) {
      final decoded = jsonDecode(savedSites) as List;

      sites = decoded
          .map((site) => Map<String, dynamic>.from(site))
          .toList();
    } else {
      // Support the existing single-region version.
      final lat1 = prefs.getDouble('lat1');
      final lng1 = prefs.getDouble('lng1');
      final lat2 = prefs.getDouble('lat2');
      final lng2 = prefs.getDouble('lng2');

      if (lat1 != null &&
          lng1 != null &&
          lat2 != null &&
          lng2 != null) {
        sites.add({
          'id': DateTime.now().millisecondsSinceEpoch.toString(),
          'name': 'Main Project Site',
          'lat1': lat1,
          'lng1': lng1,
          'lat2': lat2,
          'lng2': lng2,
        });

        await saveSites();
      }
    }

    if (FirebaseAuth.instance.currentUser != null) {
      try {
        final snapshot = await FirebaseFirestore.instance
            .collection('projectSites')
            .get();

        if (snapshot.docs.isNotEmpty) {
          final firestoreSites = snapshot.docs.map((doc) {
            final data = Map<String, dynamic>.from(doc.data());
            data['id'] ??= doc.id;
            return data;
          }).toList();

          final knownIds = firestoreSites
              .map((site) => site['id'].toString())
              .toSet();

          await _mergeLocalAndFirestoreSites(firestoreSites);

          for (final localSite in sites) {
            if (!knownIds.contains(localSite['id'].toString())) {
              await FirebaseFirestore.instance
                  .collection('projectSites')
                  .doc(localSite['id'].toString())
                  .set(localSite, SetOptions(merge: true));
            }
          }

          sites = firestoreSites;
          await _saveSitesLocally();
        } else if (sites.isNotEmpty) {
          for (final site in sites) {
            await FirebaseFirestore.instance
                .collection('projectSites')
                .doc(site['id'].toString())
                .set(site, SetOptions(merge: true));
          }
        }
      } catch (_) {
        // Local project sites remain usable if Firestore is unavailable.
      }
    }

    if (mounted) {
      setState(() {
        if (sites.isNotEmpty) {
          selectedSiteIndex = 0;
        }
      });
    }

    if (sites.isNotEmpty) {
      selectSite(0);
    }
  }

  Future<void> _mergeLocalAndFirestoreSites(
    List<Map<String, dynamic>> firestoreSites,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final savedSites = prefs.getString('project_sites');

    if (savedSites == null) return;

    final decoded = jsonDecode(savedSites) as List;
    final localSites = decoded
        .map((site) => Map<String, dynamic>.from(site))
        .toList();

    final combined = List<Map<String, dynamic>>.from(firestoreSites);

    for (final localSite in localSites) {
      final id = localSite['id'].toString();
      final existingIndex = combined
          .indexWhere((site) => site['id'].toString() == id);

      if (existingIndex == -1) {
        combined.add(localSite);
      }
    }

    firestoreSites
      ..clear()
      ..addAll(combined);
  }

  Future<void> _saveSitesLocally() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setString('project_sites', jsonEncode(sites));

    if (sites.isNotEmpty) {
      final site = sites.first;

      await prefs.setDouble('lat1', (site['lat1'] as num).toDouble());
      await prefs.setDouble('lng1', (site['lng1'] as num).toDouble());
      await prefs.setDouble('lat2', (site['lat2'] as num).toDouble());
      await prefs.setDouble('lng2', (site['lng2'] as num).toDouble());
    }
  }

  Future<void> saveSites() async {
    await _saveSitesLocally();

    if (FirebaseAuth.instance.currentUser == null) return;

    try {
      final firestore = FirebaseFirestore.instance;
      final snapshot = await firestore.collection('projectSites').get();

      final firestoreIds = snapshot.docs.map((doc) => doc.id).toSet();
      final currentIds = sites
          .map((site) => site['id'].toString())
          .toSet();

      for (final site in sites) {
        await firestore
            .collection('projectSites')
            .doc(site['id'].toString())
            .set(site, SetOptions(merge: true));
      }

      for (final deletedId in firestoreIds.difference(currentIds)) {
        await firestore.collection('projectSites').doc(deletedId).delete();
      }
    } catch (_) {
      // The complete local copy remains available for the existing app.
    }
  }

  void selectSite(int index) {
    final site = sites[index];

    setState(() {
      selectedSiteIndex = index;

      firstCorner = LatLng(
        (site['lat1'] as num).toDouble(),
        (site['lng1'] as num).toDouble(),
      );

      secondCorner = LatLng(
        (site['lat2'] as num).toDouble(),
        (site['lng2'] as num).toDouble(),
      );

      siteNameController.text = site['name'] ?? '';
    });

    final bounds = LatLngBounds.fromPoints([
      firstCorner!,
      secondCorner!,
    ]);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        mapController.fitCamera(
          CameraFit.bounds(
            bounds: bounds,
            padding: const EdgeInsets.all(60),
          ),
        );
      }
    });
  }

  void startNewSite() {
    setState(() {
      selectedSiteIndex = null;
      firstCorner = null;
      secondCorner = null;
      siteNameController.clear();
    });
  }

  void selectCorner(LatLng point) {
    setState(() {
      if (firstCorner == null || secondCorner != null) {
        firstCorner = point;
        secondCorner = null;
      } else {
        secondCorner = point;
      }
    });
  }

  Future<void> saveSite() async {
    final name = siteNameController.text.trim();

    if (name.isEmpty) {
      showMessage('Please enter project site name');
      return;
    }

    if (firstCorner == null || secondCorner == null) {
      showMessage('Please select both region corners on the map');
      return;
    }

    setState(() => isSaving = true);

    try {
      final site = {
        'id': selectedSiteIndex == null
            ? DateTime.now().millisecondsSinceEpoch.toString()
            : sites[selectedSiteIndex!]['id'],
        'name': name,
        'lat1': firstCorner!.latitude,
        'lng1': firstCorner!.longitude,
        'lat2': secondCorner!.latitude,
        'lng2': secondCorner!.longitude,
      };

      if (selectedSiteIndex == null) {
        sites.add(site);
        selectedSiteIndex = sites.length - 1;
      } else {
        sites[selectedSiteIndex!] = site;
      }

      await saveSites();

      if (!mounted) return;

      setState(() {});
      showMessage('Project site saved successfully!');
    } catch (e) {
      showMessage('Unable to save site: $e');
    } finally {
      if (mounted) {
        setState(() => isSaving = false);
      }
    }
  }

  Future<void> deleteSite(int index) async {
    setState(() {
      sites.removeAt(index);
      selectedSiteIndex = null;
      firstCorner = null;
      secondCorner = null;
      siteNameController.clear();
    });

    await saveSites();

    if (mounted) {
      setState(() {});
      showMessage('Project site deleted');
    }
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget buildMap() {
    LatLngBounds? bounds;

    if (firstCorner != null && secondCorner != null) {
      bounds = LatLngBounds.fromPoints([
        firstCorner!,
        secondCorner!,
      ]);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        height: 420,
        child: FlutterMap(
          mapController: mapController,
          options: MapOptions(
            initialCenter: const LatLng(11.6643, 78.1460),
            initialZoom: 13,
            onTap: (tapPosition, point) {
              selectCorner(point);
            },
          ),
          children: [
            TileLayer(
              urlTemplate:
              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.cygnus.attendance',
            ),
            if (bounds != null)
              PolygonLayer(
                polygons: [
                  Polygon(
                    points: [
                      LatLng(bounds.south, bounds.west),
                      LatLng(bounds.south, bounds.east),
                      LatLng(bounds.north, bounds.east),
                      LatLng(bounds.north, bounds.west),
                    ],
                    color: green.withOpacity(0.20),
                    borderColor: green,
                    borderStrokeWidth: 3,
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                if (firstCorner != null)
                  Marker(
                    point: firstCorner!,
                    width: 45,
                    height: 45,
                    child: const Icon(
                      Icons.location_on,
                      color: Colors.red,
                      size: 40,
                    ),
                  ),
                if (secondCorner != null)
                  Marker(
                    point: secondCorner!,
                    width: 45,
                    height: 45,
                    child: const Icon(
                      Icons.location_on,
                      color: Colors.blue,
                      size: 40,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget buildSiteCard(int index) {
    final site = sites[index];
    final selected = selectedSiteIndex == index;

    return Card(
      elevation: 0,
      color: selected ? const Color(0xFFECE5FF) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? purple : Colors.black12,
        ),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: selected ? purple : background,
          child: Icon(
            Icons.location_city,
            color: selected ? Colors.white : navy,
          ),
        ),
        title: Text(
          site['name'] ?? 'Project Site',
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: navy,
          ),
        ),
        subtitle: const Text('Project region saved'),
        onTap: () => selectSite(index),
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline, color: Colors.red),
          onPressed: () => deleteSite(index),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        title: const Text(
          'Project Site Management',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: navy,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Manage Project Locations',
                  style: TextStyle(
                    fontSize: 27,
                    fontWeight: FontWeight.bold,
                    color: navy,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Add multiple project sites and define a permitted region for each site.',
                  style: TextStyle(color: Colors.black54),
                ),
                const SizedBox(height: 22),

                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Project Sites',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: startNewSite,
                      icon: const Icon(Icons.add),
                      label: const Text('Add New Site'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: purple,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                if (sites.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('No project sites added yet.'),
                    ),
                  )
                else
                  ...List.generate(
                    sites.length,
                        (index) => buildSiteCard(index),
                  ),

                const SizedBox(height: 25),

                const Text(
                  'Site Details',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: navy,
                  ),
                ),
                const SizedBox(height: 12),

                TextField(
                  controller: siteNameController,
                  decoration: InputDecoration(
                    labelText: 'Project Site Name',
                    hintText: 'Example: Chennai Construction Site',
                    prefixIcon: const Icon(Icons.business),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                const Text(
                  'Select Region on Map',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: navy,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Tap two opposite corners on the map to create the permitted rectangular region.',
                  style: TextStyle(color: Colors.black54),
                ),
                const SizedBox(height: 14),

                buildMap(),

                const SizedBox(height: 15),

                Card(
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          firstCorner == null
                              ? 'First corner: Not selected'
                              : 'First corner: ${firstCorner!.latitude.toStringAsFixed(6)}, ${firstCorner!.longitude.toStringAsFixed(6)}',
                        ),
                        const SizedBox(height: 10),
                        Text(
                          secondCorner == null
                              ? 'Second corner: Not selected'
                              : 'Second corner: ${secondCorner!.latitude.toStringAsFixed(6)}, ${secondCorner!.longitude.toStringAsFixed(6)}',
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 18),

                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: startNewSite,
                        child: const Text('Clear / New Site'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: isSaving ? null : saveSite,
                        icon: const Icon(Icons.save),
                        label: Text(
                          isSaving ? 'Saving...' : 'Save Project Site',
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}