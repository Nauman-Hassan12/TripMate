import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/trip.dart';

class TripDatabase {
  TripDatabase._();
  static final instance=TripDatabase._();
  static Database? _db;
  Future<Database> get database async {
    if(_db!=null) return _db!;
    final dir=await getDatabasesPath();
    _db=await openDatabase(join(dir,'tripmate.db'),version:1,onCreate:(db,v)=>db.execute('CREATE TABLE trips (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, destination TEXT NOT NULL, startDate TEXT NOT NULL, endDate TEXT NOT NULL, budget REAL NOT NULL)'));
    return _db!;
  }
  Future<List<Trip>> getTrips() async {final db=await database; final rows=await db.query('trips',orderBy:'id DESC');return rows.map(Trip.fromMap).toList();}
  Future<int> add(Trip t) async=>(await database).insert('trips',t.toMap());
  Future<int> update(Trip t) async=>(await database).update('trips',t.toMap(),where:'id=?',whereArgs:[t.id]);
  Future<int> delete(int id) async=>(await database).delete('trips',where:'id=?',whereArgs:[id]);
}
