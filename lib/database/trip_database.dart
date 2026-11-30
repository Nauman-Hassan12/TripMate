import 'package:path/path.dart'; import 'package:sqflite/sqflite.dart';
import '../models/trip.dart'; import '../models/itinerary_item.dart';
class TripDatabase {
 TripDatabase._(); static final instance=TripDatabase._(); static Database? _db;
 Future<Database> get database async {if(_db!=null)return _db!; final dir=await getDatabasesPath();
 _db=await openDatabase(join(dir,'tripmate.db'),version:2,onCreate:(db,v)async{
 await db.execute('CREATE TABLE trips (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, destination TEXT NOT NULL, startDate TEXT NOT NULL, endDate TEXT NOT NULL, budget REAL NOT NULL)');
 await db.execute('CREATE TABLE itinerary (id INTEGER PRIMARY KEY AUTOINCREMENT, tripId INTEGER NOT NULL, day TEXT NOT NULL, time TEXT NOT NULL, title TEXT NOT NULL, notes TEXT NOT NULL)');},
 onUpgrade:(db,o,n)async{if(o<2)await db.execute('CREATE TABLE itinerary (id INTEGER PRIMARY KEY AUTOINCREMENT, tripId INTEGER NOT NULL, day TEXT NOT NULL, time TEXT NOT NULL, title TEXT NOT NULL, notes TEXT NOT NULL)');});return _db!;}
 Future<List<Trip>> getTrips()async=>(await(await database).query('trips',orderBy:'id DESC')).map(Trip.fromMap).toList();
 Future<int> add(Trip t)async=>(await database).insert('trips',t.toMap());
 Future<int> update(Trip t)async=>(await database).update('trips',t.toMap(),where:'id=?',whereArgs:[t.id]);
 Future<int> delete(int id)async{final db=await database;await db.delete('itinerary',where:'tripId=?',whereArgs:[id]);return db.delete('trips',where:'id=?',whereArgs:[id]);}
 Future<List<ItineraryItem>> getItems(int id)async=>(await(await database).query('itinerary',where:'tripId=?',whereArgs:[id],orderBy:'day,time')).map(ItineraryItem.fromMap).toList();
 Future<int> addItem(ItineraryItem i)async=>(await database).insert('itinerary',i.toMap());
 Future<int> updateItem(ItineraryItem i)async=>(await database).update('itinerary',i.toMap(),where:'id=?',whereArgs:[i.id]);
 Future<int> deleteItem(int id)async=>(await database).delete('itinerary',where:'id=?',whereArgs:[id]);
}
