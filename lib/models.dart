import 'dart:convert';
import 'performer_assignment.dart';

class Client {
  Client({
    required this.id,
    required this.name,
    this.phone = '',
    this.car = '',
    this.source = '',
    this.note = '',
    this.lastContact = '',
    this.status = 'Новый лид',
    this.responsible = '',
    this.telegramChatId = '',
    this.vkPeerId = '',
    List<String>? phones,
    List<String>? cars,
    Map<String, String>? vehicleIds,
  }) : phones = List<String>.from(phones ?? const []),
       cars = List<String>.from(cars ?? const []),
       vehicleIds = Map<String, String>.from(vehicleIds ?? const {}) {
    if (phone.trim().isNotEmpty && !this.phones.contains(phone.trim())) {
      this.phones.add(phone.trim());
    }
    if (car.trim().isNotEmpty && !this.cars.contains(car.trim())) {
      this.cars.add(car.trim());
    }
    _syncVehicleIds();
  }
  final String id;
  String name;
  String phone;
  String car;
  String source;
  String note;
  String lastContact;
  String status;
  String responsible;
  String telegramChatId;
  String vkPeerId;
  final List<String> phones;
  final List<String> cars;
  final Map<String, String> vehicleIds;
  final List<String> carHistory = [];
  final List<String> interactionHistory = [];
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'phone': phone,
    'car': car,
    'source': source,
    'note': note,
    'lastContact': lastContact,
    'status': status,
    'responsible': responsible,
    'telegramChatId': telegramChatId,
    'vkPeerId': vkPeerId,
    'phones': phones,
    'cars': cars,
    'vehicleIds': vehicleIds,
    'carHistory': carHistory,
    'interactionHistory': interactionHistory,
  };
  factory Client.fromJson(Map<String, dynamic> j) =>
      Client(
          id: '${j['id']}',
          name: '${j['name'] ?? ''}',
          phone: '${j['phone'] ?? ''}',
          car: '${j['car'] ?? ''}',
          source: '${j['source'] ?? ''}',
          note: '${j['note'] ?? ''}',
          lastContact: '${j['lastContact'] ?? ''}',
          status: '${j['status'] ?? 'Новый лид'}',
          responsible: '${j['responsible'] ?? ''}',
          telegramChatId: '${j['telegramChatId'] ?? ''}',
          vkPeerId: '${j['vkPeerId'] ?? ''}',
          phones: (j['phones'] as List? ?? [])
              .map((x) => x.toString())
              .toList(),
          cars: (j['cars'] as List? ?? []).map((x) => x.toString()).toList(),
          vehicleIds: j['vehicleIds'] is Map
              ? (j['vehicleIds'] as Map).map(
                  (key, value) => MapEntry(key.toString(), value.toString()),
                )
              : null,
        )
        ..carHistory.addAll(
          (j['carHistory'] as List? ?? []).map((x) => x.toString()),
        )
        ..interactionHistory.addAll(
          (j['interactionHistory'] as List? ?? []).map((x) => x.toString()),
        );

  void syncVehicleIds() => _syncVehicleIds();

  String? vehicleIdFor(String carName) => vehicleIds[carName.trim()];

  void _syncVehicleIds() {
    final activeCars = cars
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toSet();
    vehicleIds.removeWhere((carName, _) => !activeCars.contains(carName));
    for (final carName in activeCars) {
      vehicleIds.putIfAbsent(carName, () => stableVehicleId(id, carName));
    }
  }
}

class StockItem {
  StockItem({
    required this.id,
    required this.name,
    this.unit = 'шт.',
    this.quantity = 0,
    this.minQuantity = 0,
    this.purchasePrice = 0,
    this.supplier = '',
    this.category = 'Без категории',
  });
  final String id;
  String name;
  String unit;
  double quantity;
  double minQuantity;
  double purchasePrice;
  String supplier;
  String category;
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'unit': unit,
    'quantity': quantity,
    'minQuantity': minQuantity,
    'purchasePrice': purchasePrice,
    'supplier': supplier,
    'category': category,
  };
  factory StockItem.fromJson(Map<String, dynamic> j) => StockItem(
    id: '${j['id']}',
    name: '${j['name'] ?? ''}',
    unit: '${j['unit'] ?? 'шт.'}',
    quantity: (j['quantity'] as num?)?.toDouble() ?? 0,
    minQuantity: (j['minQuantity'] as num?)?.toDouble() ?? 0,
    purchasePrice: (j['purchasePrice'] as num?)?.toDouble() ?? 0,
    supplier: '${j['supplier'] ?? ''}',
    category: '${j['category'] ?? 'Без категории'}',
  );
}

class Product {
  Product({
    required this.id,
    required this.name,
    this.sku = '',
    this.category = 'Без категории',
    this.size = '',
    this.description = '',
    this.attributes = const {},
    this.price = 0,
    this.purchasePrice = 0,
    this.quantity = 0,
    this.minQuantity = 0,
    this.supplier = '',
    this.photo = '',
    this.deliveryId = '',
    this.photos = const [],
    this.costPrice,
    this.marketplacePrice = 0,
    this.marketplaceUrl = '',
    this.marketplace = '',
    this.avitoItemId = '',
    this.avitoViews = 0,
    this.avitoContacts = 0,
    this.avitoFavorites = 0,
    this.avitoStatsAt = 0,
    this.discountPercent = 30,
    this.salePercent = 0,
    this.saleBasePrice = 0,
    this.myPriceOverride,
    this.sold = false,
    this.soldAt = 0,
    this.status = 'in_stock',
    this.salePrice = 0,
    this.sales = const [],
    this.statusEvents = const [],
    this.operations = const [],
    this.updatedAt = 0,
  });

  double get myPrice =>
      myPriceOverride ??
      marketplacePrice * (1 - discountPercent.clamp(0, 100) / 100);

  double get amount => myPrice * quantity;
  final String id;
  String name;
  String sku;
  String category;
  String size;
  String description;
  Map<String, String> attributes;
  double price;
  double purchasePrice;
  double quantity;
  double minQuantity;
  String supplier;
  String photo;
  String deliveryId;
  List<String> photos;
  double? costPrice;
  double marketplacePrice;
  String marketplaceUrl;
  String marketplace;
  String avitoItemId;
  int avitoViews;
  int avitoContacts;
  int avitoFavorites;
  int avitoStatsAt;
  double discountPercent;
  double salePercent;
  double saleBasePrice;
  double? myPriceOverride;
  bool sold;
  int soldAt;
  String status;
  double salePrice;
  List<ProductSale> sales;
  List<Map<String, dynamic>> operations;
  // Server-derived financial data stays separate from editable product JSON.
  AvitoProductExpenses? avitoExpenses;
  // Read-only server stock report; excluded from editable product JSON.
  Map<String, dynamic>? avitoStockSnapshot;
  String? avitoExpenseError;
  double avitoSoldUnits = 0;
  double? get avitoUnitExpense => avitoExpenses == null || avitoSoldUnits <= 0
      ? null
      : avitoExpenses!.total / avitoSoldUnits;
  double? get unitCost =>
      costPrice ?? (purchasePrice > 0 ? purchasePrice : null);
  double get sellingExpenses =>
      sales.where((s) => !s.refunded).fold(0.0, (v, s) => v + s.expenseTotal);
  List<ProductStatusEvent> statusEvents;
  int updatedAt;

  int get soldTimestamp {
    if (soldAt > 0) return soldAt;
    for (final event in statusEvents.reversed) {
      if (event.status == 'sold') {
        return DateTime.tryParse(event.at)?.millisecondsSinceEpoch ?? 0;
      }
    }
    return 0;
  }

  bool get onSale => salePercent > 0 && saleBasePrice > 0;

  double get saleOldPrice => onSale ? saleBasePrice : myPrice;

  double get saleNewPrice =>
      onSale ? saleBasePrice * (1 - salePercent / 100) : myPrice;

  String get marketplaceKey {
    if (marketplace == 'wb' || marketplace == 'ozon') return marketplace;
    final link = marketplaceUrl.toLowerCase();
    if (link.contains('wildberries') || link.contains('wb.ru')) return 'wb';
    if (link.contains('ozon')) return 'ozon';
    final digits = link.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return '';
    return digits.length >= 10 ? 'ozon' : 'wb';
  }

  String get marketplaceProductUrl {
    final link = marketplaceUrl.trim();
    if (link.startsWith('http')) return link;
    final key = marketplaceKey;
    final article = link.replaceAll(RegExp(r'\D'), '');
    if (article.isEmpty) return '';
    if (key == 'ozon') return 'https://www.ozon.ru/product/$article/';
    if (key == 'wb') {
      return 'https://www.wildberries.ru/catalog/$article/detail.aspx';
    }
    return '';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'sku': sku,
    'category': category,
    'size': size,
    'description': description,
    'attributes': attributes,
    'price': price,
    'purchasePrice': purchasePrice,
    'quantity': quantity,
    'minQuantity': minQuantity,
    'supplier': supplier,
    'photo': photo,
    'deliveryId': deliveryId,
    'photos': photos,
    'costPrice': costPrice,
    'marketplacePrice': marketplacePrice,
    'marketplaceUrl': marketplaceUrl,
    'marketplace': marketplace,
    'avitoItemId': avitoItemId,
    'avitoViews': avitoViews,
    'avitoContacts': avitoContacts,
    'avitoFavorites': avitoFavorites,
    'avitoStatsAt': avitoStatsAt,
    'discountPercent': discountPercent,
    'salePercent': salePercent,
    'saleBasePrice': saleBasePrice,
    'myPriceOverride': myPriceOverride,
    'sold': sold,
    'soldAt': soldAt,
    'status': status,
    'salePrice': salePrice,
    'sales': sales.map((s) => s.toJson()).toList(),
    'statusEvents': statusEvents.map((e) => e.toJson()).toList(),
    'operations': operations,
    'updatedAt': updatedAt,
  };
  factory Product.fromJson(Map<String, dynamic> j) => Product(
    id: '${j['id']}',
    name: '${j['name'] ?? ''}',
    sku: '${j['sku'] ?? ''}',
    category: '${j['category'] ?? 'Без категории'}',
    size: '${j['size'] ?? ''}',
    description: '${j['description'] ?? ''}',
    attributes:
        (j['attributes'] as Map?)?.map(
          (key, value) => MapEntry('$key', '$value'),
        ) ??
        const {},
    price: (j['price'] as num?)?.toDouble() ?? 0,
    purchasePrice: (j['purchasePrice'] as num?)?.toDouble() ?? 0,
    quantity: (j['quantity'] as num?)?.toDouble() ?? 0,
    minQuantity: (j['minQuantity'] as num?)?.toDouble() ?? 0,
    supplier: '${j['supplier'] ?? ''}',
    photo: '${j['photo'] ?? ''}',
    deliveryId: '${j['deliveryId'] ?? ''}',
    photos: (j['photos'] as List? ?? const [])
        .map((e) => e.toString())
        .toList(),
    costPrice: (j['costPrice'] as num?)?.toDouble(),
    marketplacePrice: (j['marketplacePrice'] as num?)?.toDouble() ?? 0,
    marketplaceUrl: '${j['marketplaceUrl'] ?? ''}',
    marketplace: '${j['marketplace'] ?? ''}',
    avitoItemId: '${j['avitoItemId'] ?? ''}',
    avitoViews: (j['avitoViews'] as num?)?.toInt() ?? 0,
    avitoContacts: (j['avitoContacts'] as num?)?.toInt() ?? 0,
    avitoFavorites: (j['avitoFavorites'] as num?)?.toInt() ?? 0,
    avitoStatsAt: (j['avitoStatsAt'] as num?)?.toInt() ?? 0,
    discountPercent: (j['discountPercent'] as num?)?.toDouble() ?? 30,
    salePercent: (j['salePercent'] as num?)?.toDouble() ?? 0,
    saleBasePrice: (j['saleBasePrice'] as num?)?.toDouble() ?? 0,
    myPriceOverride: (j['myPriceOverride'] as num?)?.toDouble(),
    sold: j['sold'] == true,
    soldAt: (j['soldAt'] as num?)?.toInt() ?? 0,
    status: '${j['status'] ?? (j['sold'] == true ? 'sold' : 'in_stock')}',
    salePrice: (j['salePrice'] as num?)?.toDouble() ?? 0,
    sales: (j['sales'] as List? ?? const [])
        .whereType<Map>()
        .map((s) => ProductSale.fromJson(Map<String, dynamic>.from(s)))
        .toList(),
    statusEvents: (j['statusEvents'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => ProductStatusEvent.fromJson(Map<String, dynamic>.from(e)))
        .toList(),
    operations: (j['operations'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(),
    updatedAt: (j['updatedAt'] as num?)?.toInt() ?? 0,
  );
}

/// A sale is kept when goods return to stock; expenses belong to the operation,
/// not to an individual remaining unit of the SKU.
class ProductSale {
  ProductSale({
    required this.id,
    required this.sku,
    required this.name,
    required this.deliveryId,
    required this.quantity,
    required this.unitPrice,
    required this.date,
    this.unitCost,
    this.channel = 'Лично',
    this.expenses = const {},
    this.refunded = false,
    this.usesAvitoExpenses = false,
    this.avitoExpense,
  });
  final String id, sku, name, deliveryId, date, channel;
  final double quantity, unitPrice;
  final double? unitCost;
  final Map<String, double> expenses;
  final bool refunded;
  final bool usesAvitoExpenses;
  final double? avitoExpense;
  double get expenseTotal => usesAvitoExpenses
      ? (refunded ? 0 : avitoExpense ?? 0)
      : expenses.values.fold(0.0, (a, b) => a + b);
  double get revenue => refunded ? 0 : quantity * unitPrice;
  double? get profit => usesAvitoExpenses && avitoExpense == null && !refunded
      ? null
      : refunded
      ? -expenseTotal
      : unitCost == null
      ? null
      : revenue - unitCost! * quantity - expenseTotal;
  Map<String, dynamic> toJson() => {
    'id': id,
    'sku': sku,
    'name': name,
    'deliveryId': deliveryId,
    'quantity': quantity,
    'unitPrice': unitPrice,
    'unitCost': unitCost,
    'date': date,
    'channel': channel,
    'expenses': expenses,
    'refunded': refunded,
  };
  factory ProductSale.fromJson(Map<String, dynamic> j) => ProductSale(
    id: '${j['id']}',
    sku: '${j['sku'] ?? ''}',
    name: '${j['name'] ?? ''}',
    deliveryId: '${j['deliveryId'] ?? ''}',
    quantity: (j['quantity'] as num?)?.toDouble() ?? 1,
    unitPrice: (j['unitPrice'] as num?)?.toDouble() ?? 0,
    unitCost: (j['unitCost'] as num?)?.toDouble(),
    date: '${j['date'] ?? ''}',
    channel: '${j['channel'] ?? 'Лично'}',
    refunded: j['refunded'] == true,
    expenses: (j['expenses'] as Map? ?? {}).map(
      (k, v) => MapEntry('$k', (v as num).toDouble()),
    ),
  );
}

class AvitoProductExpenses {
  const AvitoProductExpenses({
    required this.total,
    required this.money,
    required this.bonus,
    required this.from,
    required this.to,
    required this.checkedAt,
    required this.itemId,
    required this.userId,
  });
  final double total;
  final double? money, bonus;
  final String from, to, itemId, userId;
  final int checkedAt;
}

extension ProductStatusRecording on Product {
  void recordStatusEvent(String status, double quantity, {DateTime? at}) {
    final events = List<ProductStatusEvent>.from(statusEvents)
      ..add(
        ProductStatusEvent(
          status: status,
          at: (at ?? DateTime.now()).toIso8601String(),
          quantity: quantity,
        ),
      );
    statusEvents = events.length > 50
        ? events.sublist(events.length - 50)
        : events;
  }
}

class ProductStatusEvent {
  ProductStatusEvent({
    required this.status,
    required this.at,
    required this.quantity,
  });
  final String status;
  final String at;
  final double quantity;
  Map<String, dynamic> toJson() => {
    'status': status,
    'at': at,
    'quantity': quantity,
  };
  factory ProductStatusEvent.fromJson(Map<String, dynamic> j) =>
      ProductStatusEvent(
        status: '${j['status'] ?? ''}',
        at: '${j['at'] ?? ''}',
        quantity: (j['quantity'] as num?)?.toDouble() ?? 0,
      );
}

class Delivery {
  Delivery({
    required this.id,
    required this.number,
    this.name = '',
    this.date = '',
    this.supplier = '',
    this.comment = '',
    this.totalCost = 0,
    this.trackItemCost = false,
    this.updatedAt = 0,
  });
  final String id;
  int number;
  String name;
  String date;
  String supplier;
  String comment;
  double totalCost;
  bool trackItemCost;
  int updatedAt;
  Map<String, dynamic> toJson() => {
    'id': id,
    'number': number,
    'name': name,
    'date': date,
    'supplier': supplier,
    'comment': comment,
    'totalCost': totalCost,
    'trackItemCost': trackItemCost,
    'updatedAt': updatedAt,
  };
  factory Delivery.fromJson(Map<String, dynamic> j) => Delivery(
    id: '${j['id']}',
    number: (j['number'] as num?)?.toInt() ?? 0,
    name: '${j['name'] ?? ''}',
    date: '${j['date'] ?? ''}',
    supplier: '${j['supplier'] ?? ''}',
    comment: '${j['comment'] ?? ''}',
    totalCost: (j['totalCost'] as num?)?.toDouble() ?? 0,
    trackItemCost: j['trackItemCost'] == true,
    updatedAt: (j['updatedAt'] as num?)?.toInt() ?? 0,
  );
}

class StockMovement {
  StockMovement({
    required this.id,
    required this.itemId,
    required this.type,
    required this.quantity,
    required this.date,
    this.note = '',
    this.dealId = '',
    this.service = '',
    this.unitPrice = 0,
  });
  final String id;
  final String itemId;
  final String type;
  final double quantity;
  final String date;
  final String note;
  final String dealId;
  final String service;
  final double unitPrice;
  double costAt(double unitPrice) => quantity * unitPrice;
  Map<String, dynamic> toJson() => {
    'id': id,
    'itemId': itemId,
    'type': type,
    'quantity': quantity,
    'date': date,
    'note': note,
    'dealId': dealId,
    'service': service,
    'unitPrice': unitPrice,
  };
  factory StockMovement.fromJson(Map<String, dynamic> j) => StockMovement(
    id: '${j['id']}',
    itemId: '${j['itemId']}',
    type: '${j['type']}',
    quantity: (j['quantity'] as num?)?.toDouble() ?? 0,
    date: '${j['date'] ?? ''}',
    note: '${j['note'] ?? ''}',
    dealId: '${j['dealId'] ?? ''}',
    service: '${j['service'] ?? ''}',
    unitPrice: (j['unitPrice'] as num?)?.toDouble() ?? 0,
  );
}

class AuditEntry {
  AuditEntry({
    required this.action,
    required this.entity,
    required this.date,
    this.details = '',
    this.actor = '',
  });
  final String action;
  final String entity;
  final String date;
  final String details;
  final String actor;
  Map<String, dynamic> toJson() => {
    'action': action,
    'entity': entity,
    'date': date,
    'details': details,
    'actor': actor,
  };
  factory AuditEntry.fromJson(Map<String, dynamic> j) => AuditEntry(
    action: '${j['action'] ?? ''}',
    entity: '${j['entity'] ?? ''}',
    date: '${j['date'] ?? ''}',
    details: '${j['details'] ?? ''}',
    actor: '${j['actor'] ?? ''}',
  );
}

class UserProfile {
  UserProfile({
    required this.id,
    required this.name,
    required this.role,
    this.active = true,
    this.payoutPercent,
    Map<String, String>? permissions,
  }) : permissions = Map<String, String>.from(permissions ?? const {});

  final String id;
  String name;
  String role;
  bool active;
  double? payoutPercent;
  Map<String, String> permissions;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'role': role,
    'active': active,
    'payoutPercent': payoutPercent,
    'permissions': permissions,
  };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
    id: '${json['id'] ?? ''}',
    name: '${json['name'] ?? ''}',
    role: '${json['role'] ?? 'Только просмотр'}',
    active: json['active'] != false,
    payoutPercent: (json['payoutPercent'] as num?)?.toDouble(),
    permissions: json['permissions'] is Map
        ? (json['permissions'] as Map).map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          )
        : null,
  );
}

/// Typed representation of a deal used at module boundaries. The legacy
/// Sheets adapter may still expose rows, but business logic can validate data
/// without indexing arbitrary cells.
class Deal {
  Deal({
    required this.id,
    required this.date,
    required this.clientId,
    required this.clientName,
    this.phone = '',
    this.car = '',
    this.service = '',
    this.performers = '',
    this.status = 'Новый лид',
    this.revenue = 0,
    this.expenses = 0,
    this.workerPayout = 0,
    this.historicalEgorPayout = 0,
    this.performerShares = const [],
    this.businessReserve = 0,
    this.ownerProfit = 0,
    this.source = '',
    this.comment = '',
  });
  final String id;
  String date;
  String clientId;
  String clientName;
  String phone;
  String car;
  String service;

  /// Исполнитель(и) из строки сделки. Хранятся строкой для совместимости с
  /// импортом из Sheets; аналитика делит общую выплату между именами.
  String performers;
  String status;
  double revenue;
  double expenses;
  double workerPayout;
  final double historicalEgorPayout;
  final List<PerformerShare> performerShares;
  double businessReserve;
  double ownerProfit;
  String source;
  String comment;
  double get profit => revenue - expenses;
  List<String> validate() {
    final errors = <String>[];
    if (revenue < 0) errors.add('Выручка не может быть отрицательной');
    if (expenses < 0) errors.add('Расходы не могут быть отрицательными');
    return errors;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date,
    'clientId': clientId,
    'clientName': clientName,
    'phone': phone,
    'car': car,
    'service': service,
    'performers': performers,
    'status': status,
    'revenue': revenue,
    'expenses': expenses,
    'workerPayout': workerPayout,
    'historicalEgorPayout': historicalEgorPayout,
    'performerShares': performerShares.map((share) => share.toJson()).toList(),
    'businessReserve': businessReserve,
    'ownerProfit': ownerProfit,
    'source': source,
    'comment': comment,
  };

  factory Deal.fromJson(Map<String, dynamic> j) => Deal(
    id: '${j['id'] ?? ''}',
    date: '${j['date'] ?? ''}',
    clientId: '${j['clientId'] ?? ''}',
    clientName: '${j['clientName'] ?? ''}',
    phone: '${j['phone'] ?? ''}',
    car: '${j['car'] ?? ''}',
    service: '${j['service'] ?? ''}',
    performers: '${j['performers'] ?? ''}',
    status: '${j['status'] ?? 'Новый лид'}',
    revenue: (j['revenue'] as num?)?.toDouble() ?? 0,
    expenses: (j['expenses'] as num?)?.toDouble() ?? 0,
    workerPayout: (j['workerPayout'] as num?)?.toDouble() ?? 0,
    historicalEgorPayout: (j['historicalEgorPayout'] as num?)?.toDouble() ?? 0,
    performerShares: readPerformerShares([
      for (var i = 0; i < 22; i++) '',
      jsonEncode(j['performerShares'] ?? []),
    ]),
    businessReserve: (j['businessReserve'] as num?)?.toDouble() ?? 0,
    ownerProfit: (j['ownerProfit'] as num?)?.toDouble() ?? 0,
    source: '${j['source'] ?? ''}',
    comment: '${j['comment'] ?? ''}',
  );

  factory Deal.fromRow(List<String> row, {String? id}) {
    double amount(int index) => index < row.length
        ? double.tryParse(
                row[index].replaceAll(' ', '').replaceAll(',', '.'),
              ) ??
              0
        : 0;
    final persistedId = row.length > 21 ? row[21].trim() : '';
    final stableId =
        id ??
        (persistedId.isNotEmpty
            ? persistedId
            : Uri.encodeComponent(
                '${row.isNotEmpty ? row[0] : ''}|${row.length > 2 ? row[2] : ''}|${row.length > 3 ? row[3] : ''}|${row.length > 17 ? row[17] : ''}',
              ));
    final phone = row.length > 2 ? row[2].trim() : '';
    final name = row.length > 17 && row[17].isNotEmpty
        ? row[17]
        : (row.length > 2 ? row[2] : '');
    final clientId = stableClientId(phone: phone, name: name);
    return Deal(
      id: stableId,
      date: row.isNotEmpty ? row[0] : '',
      clientId: clientId,
      clientName: name,
      phone: phone,
      car: row.length > 1 ? row[1] : '',
      service: row.length > 3 ? row[3] : '',
      performers: row.length > 4 ? row[4] : '',
      status: row.length > 16 ? row[16] : 'Новый лид',
      revenue: amount(5),
      expenses: amount(6),
      workerPayout: amount(9),
      historicalEgorPayout: amount(15),
      performerShares: readPerformerShares(row),
      businessReserve: amount(11),
      ownerProfit: amount(12),
      source: row.length > 18 ? row[18] : '',
      comment: row.length > 19 ? row[19] : '',
    );
  }
}

String stableVehicleId(String clientId, String carName) =>
    'vehicle-$clientId-${Uri.encodeComponent(carName.trim().toLowerCase())}';

String stableClientId({required String phone, required String name}) {
  var digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length == 11 && digits.startsWith('8')) {
    digits = '7${digits.substring(1)}';
  }
  if (digits.isNotEmpty) return 'client-phone-$digits';
  return 'client-name-${Uri.encodeComponent(name.trim().toLowerCase())}';
}

/// RFC4180-compatible parser supporting quoted commas and escaped quotes.
List<String> parseCsvLine(String line) {
  final out = <String>[];
  var cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (c == '"') {
      if (quoted && i + 1 < line.length && line[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = !quoted;
      }
    } else if (c == ',' && !quoted) {
      out.add(cell.toString());
      cell = StringBuffer();
    } else {
      cell.write(c);
    }
  }
  out.add(cell.toString());
  return out;
}

/// Parses a complete RFC4180 CSV document, including quoted line breaks.
List<List<String>> parseCsv(String text, {bool keepEmptyRows = false}) {
  final rows = <List<String>>[];
  final row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (c == '"') {
      if (quoted && i + 1 < text.length && text[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = !quoted;
      }
    } else if (c == ',' && !quoted) {
      row.add(cell.toString());
      cell.clear();
    } else if ((c == '\n' || c == '\r') && !quoted) {
      if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(cell.toString());
      cell.clear();
      if (keepEmptyRows || row.any((value) => value.isNotEmpty)) {
        rows.add(List<String>.from(row));
      }
      row.clear();
    } else {
      cell.write(c);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) {
    row.add(cell.toString());
    rows.add(row);
  }
  return rows;
}

String normalizeSku(String value) {
  final trimmed = value.trim();
  if (RegExp(r'^\d+$').hasMatch(trimmed) && trimmed.length < 4) {
    return trimmed.padLeft(4, '0');
  }
  return trimmed;
}

class Order {
  Order({
    required this.id,
    this.number = 0,
    this.date = '',
    this.customer = '',
    this.phone = '',
    this.product = '',
    this.article = '',
    this.productId = '',
    this.barcode = '',
    this.pvz = '',
    this.quantity = 1,
    this.amount = 0,
    this.status = 'new',
    this.source = 'manual',
    this.comment = '',
    this.avitoStatus = '',
    this.avitoDeadline = '',
    this.stockWrittenOff = false,
    this.stockWriteOffAt = 0,
    this.saleProductId = '',
    this.inventoryProductId = '',
    this.updatedAt = 0,
  });

  String id;
  int number;
  String date;
  String customer;
  String phone;
  String product;
  String article;

  /// Stable CRM product ID. SKU is displayed to the user, but this is used
  /// for inventory operations so a renamed article cannot break the link.
  String productId;
  String barcode;
  String pvz;
  double quantity;
  double amount;
  String status;
  String source;
  String comment;
  String avitoStatus;
  String avitoDeadline;
  bool stockWrittenOff;
  int stockWriteOffAt;
  String saleProductId;

  /// Exact split row occupied by this order (shipped/return/sale).
  String inventoryProductId;
  int updatedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'number': number,
    'date': date,
    'customer': customer,
    'phone': phone,
    'product': product,
    'article': article,
    'productId': productId,
    'barcode': barcode,
    'pvz': pvz,
    'quantity': quantity,
    'amount': amount,
    'status': status,
    'source': source,
    'comment': comment,
    'avitoStatus': avitoStatus,
    'avitoDeadline': avitoDeadline,
    'stockWrittenOff': stockWrittenOff,
    'stockWriteOffAt': stockWriteOffAt,
    'saleProductId': saleProductId,
    'inventoryProductId': inventoryProductId,
    'updatedAt': updatedAt,
  };

  factory Order.fromJson(Map<String, dynamic> j) => Order(
    id: '${j['id']}',
    number: (j['number'] as num?)?.toInt() ?? 0,
    date: '${j['date'] ?? ''}',
    customer: '${j['customer'] ?? ''}',
    phone: '${j['phone'] ?? ''}',
    product: '${j['product'] ?? ''}',
    article: '${j['article'] ?? ''}',
    productId: '${j['productId'] ?? ''}',
    barcode: '${j['barcode'] ?? ''}',
    pvz: '${j['pvz'] ?? ''}',
    quantity: (j['quantity'] as num?)?.toDouble() ?? 1,
    amount: (j['amount'] as num?)?.toDouble() ?? 0,
    status: '${j['status'] ?? 'new'}',
    source: '${j['source'] ?? 'manual'}',
    comment: '${j['comment'] ?? ''}',
    avitoStatus: '${j['avitoStatus'] ?? ''}',
    avitoDeadline: '${j['avitoDeadline'] ?? ''}',
    stockWrittenOff: j['stockWrittenOff'] == true,
    stockWriteOffAt: (j['stockWriteOffAt'] as num?)?.toInt() ?? 0,
    saleProductId: '${j['saleProductId'] ?? ''}',
    inventoryProductId: '${j['inventoryProductId'] ?? ''}',
    updatedAt: (j['updatedAt'] as num?)?.toInt() ?? 0,
  );
}
