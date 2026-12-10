#import "CFUSQLiteCleaner.h"
#import <sqlite3.h>

static NSString * const kCFUDatabasePath = @"/var/mobile/Library/CoreFollowUp/items.db";

@implementation CFUSQLiteCleaner

+ (NSString *)databasePath {
    return kCFUDatabasePath;
}

+ (BOOL)databaseExists {
    return [[NSFileManager defaultManager] fileExistsAtPath:kCFUDatabasePath];
}

+ (NSArray<NSString *> *)tableNamesInDB:(sqlite3 *)db {
    NSMutableArray<NSString *> *tables = [NSMutableArray array];
    const char *sql = "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%';";
    sqlite3_stmt *stmt = NULL;
    if (sqlite3_prepare_v2(db, sql, -1, &stmt, NULL) == SQLITE_OK) {
        while (sqlite3_step(stmt) == SQLITE_ROW) {
            const unsigned char *text = sqlite3_column_text(stmt, 0);
            if (text) {
                [tables addObject:[NSString stringWithUTF8String:(const char *)text]];
            }
        }
        sqlite3_finalize(stmt);
    }
    return tables;
}

+ (NSArray<NSString *> *)columnsForTable:(NSString *)table inDB:(sqlite3 *)db {
    NSMutableArray<NSString *> *cols = [NSMutableArray array];
    NSString *sql = [NSString stringWithFormat:@"PRAGMA table_info(\"%@\");", table];
    sqlite3_stmt *stmt = NULL;
    if (sqlite3_prepare_v2(db, sql.UTF8String, -1, &stmt, NULL) == SQLITE_OK) {
        while (sqlite3_step(stmt) == SQLITE_ROW) {
            const unsigned char *name = sqlite3_column_text(stmt, 1);
            if (name) {
                [cols addObject:[NSString stringWithUTF8String:(const char *)name]];
            }
        }
        sqlite3_finalize(stmt);
    }
    return cols;
}

+ (nullable NSString *)firstMatchingColumn:(NSArray<NSString *> *)candidates inColumns:(NSArray<NSString *> *)columns {
    for (NSString *cand in candidates) {
        for (NSString *col in columns) {
            if ([col caseInsensitiveCompare:cand] == NSOrderedSame) {
                return col;
            }
        }
    }
    return nil;
}

+ (NSArray<CFUItemModel *> *)readItemsWithLog:(NSString * _Nullable * _Nullable)logOutput {
    NSMutableArray<CFUItemModel *> *results = [NSMutableArray array];
    if (![self databaseExists]) {
        if (logOutput) *logOutput = @"SQLite items.db not found.";
        return results;
    }

    sqlite3 *db = NULL;
    if (sqlite3_open_v2(kCFUDatabasePath.UTF8String, &db, SQLITE_OPEN_READONLY, NULL) != SQLITE_OK) {
        NSString *err = db ? [NSString stringWithUTF8String:sqlite3_errmsg(db)] : @"open failed";
        if (db) sqlite3_close(db);
        if (logOutput) *logOutput = [NSString stringWithFormat:@"SQLite open error: %@", err];
        return results;
    }

    NSArray<NSString *> *tables = [self tableNamesInDB:db];
    NSString *itemsTable = nil;
    for (NSString *t in tables) {
        if ([t caseInsensitiveCompare:@"items"] == NSOrderedSame) {
            itemsTable = t;
            break;
        }
    }

    if (!itemsTable) {
        sqlite3_close(db);
        if (logOutput) *logOutput = [NSString stringWithFormat:@"No 'items' table found (tables: %@).", [tables componentsJoinedByString:@", "]];
        return results;
    }

    NSArray<NSString *> *cols = [self columnsForTable:itemsTable inDB:db];
    NSString *uidCol = [self firstMatchingColumn:@[@"uuid", @"unique_identifier", @"uniqueIdentifier", @"id"] inColumns:cols];
    NSString *clientCol = [self firstMatchingColumn:@[@"client_identifier", @"clientIdentifier", @"client_id"] inColumns:cols];
    NSString *groupCol = [self firstMatchingColumn:@[@"group_identifier", @"groupIdentifier", @"group_id"] inColumns:cols];
    NSString *titleCol = [self firstMatchingColumn:@[@"title"] inColumns:cols];
    NSString *bodyCol = [self firstMatchingColumn:@[@"body", @"informative_text", @"informativeText"] inColumns:cols];

    NSString *selectSQL = [NSString stringWithFormat:@"SELECT %@, %@, %@, %@, %@ FROM \"%@\";",
                           uidCol ? [NSString stringWithFormat:@"\"%@\"", uidCol] : @"''",
                           clientCol ? [NSString stringWithFormat:@"\"%@\"", clientCol] : @"''",
                           groupCol ? [NSString stringWithFormat:@"\"%@\"", groupCol] : @"''",
                           titleCol ? [NSString stringWithFormat:@"\"%@\"", titleCol] : @"''",
                           bodyCol ? [NSString stringWithFormat:@"\"%@\"", bodyCol] : @"''",
                           itemsTable];

    sqlite3_stmt *stmt = NULL;
    if (sqlite3_prepare_v2(db, selectSQL.UTF8String, -1, &stmt, NULL) == SQLITE_OK) {
        while (sqlite3_step(stmt) == SQLITE_ROW) {
            NSString *uid = sqlite3_column_text(stmt, 0) ? [NSString stringWithUTF8String:(const char *)sqlite3_column_text(stmt, 0)] : @"";
            NSString *client = sqlite3_column_text(stmt, 1) ? [NSString stringWithUTF8String:(const char *)sqlite3_column_text(stmt, 1)] : @"";
            NSString *group = sqlite3_column_text(stmt, 2) ? [NSString stringWithUTF8String:(const char *)sqlite3_column_text(stmt, 2)] : nil;
            NSString *title = sqlite3_column_text(stmt, 3) ? [NSString stringWithUTF8String:(const char *)sqlite3_column_text(stmt, 3)] : @"";
            NSString *body = sqlite3_column_text(stmt, 4) ? [NSString stringWithUTF8String:(const char *)sqlite3_column_text(stmt, 4)] : @"";

            CFUItemModel *model = [[CFUItemModel alloc] initWithUniqueIdentifier:uid
                                                                clientIdentifier:client
                                                                 groupIdentifier:(group.length > 0 ? group : nil)
                                                                           title:title
                                                                 informativeText:body
                                                                          source:@"SQLite"];
            [results addObject:model];
        }
        sqlite3_finalize(stmt);
        if (logOutput) *logOutput = [NSString stringWithFormat:@"SQLite read %lu item(s) from '%@'.", (unsigned long)results.count, itemsTable];
    } else {
        if (logOutput) *logOutput = [NSString stringWithFormat:@"SQLite query error: %s", sqlite3_errmsg(db)];
    }

    sqlite3_close(db);
    return results;
}

+ (BOOL)backupDatabaseWithError:(NSError **)error {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *backupPath = [kCFUDatabasePath stringByAppendingString:@".bak"];
    if ([fm fileExistsAtPath:backupPath]) {
        [fm removeItemAtPath:backupPath error:nil];
    }
    return [fm copyItemAtPath:kCFUDatabasePath toPath:backupPath error:error];
}

+ (BOOL)clearAllItemsWithBackup:(BOOL)createBackup log:(NSString * _Nullable * _Nullable)logOutput {
    if (![self databaseExists]) {
        if (logOutput) *logOutput = @"SQLite items.db does not exist.";
        return NO;
    }

    if (createBackup) {
        NSError *bakErr = nil;
        if (![self backupDatabaseWithError:&bakErr]) {
            if (logOutput) *logOutput = [NSString stringWithFormat:@"Backup failed: %@", bakErr.localizedDescription];
            return NO;
        }
    }

    sqlite3 *db = NULL;
    if (sqlite3_open_v2(kCFUDatabasePath.UTF8String, &db, SQLITE_OPEN_READWRITE, NULL) != SQLITE_OK) {
        NSString *err = db ? [NSString stringWithUTF8String:sqlite3_errmsg(db)] : @"open failed";
        if (db) sqlite3_close(db);
        if (logOutput) *logOutput = [NSString stringWithFormat:@"SQLite open RW error: %@", err];
        return NO;
    }

    NSArray<NSString *> *tables = [self tableNamesInDB:db];
    char *errMsg = NULL;
    sqlite3_exec(db, "BEGIN TRANSACTION;", NULL, NULL, NULL);

    NSInteger clearedTables = 0;
    for (NSString *table in tables) {
        // Avoid touching metadata/version tables if present
        if ([table.lowercaseString containsString:@"version"] || [table.lowercaseString containsString:@"meta"]) {
            continue;
        }
        NSString *delSQL = [NSString stringWithFormat:@"DELETE FROM \"%@\";", table];
        if (sqlite3_exec(db, delSQL.UTF8String, NULL, NULL, &errMsg) == SQLITE_OK) {
            clearedTables++;
        } else if (errMsg) {
            sqlite3_free(errMsg);
            errMsg = NULL;
        }
    }

    int commitRC = sqlite3_exec(db, "COMMIT;", NULL, NULL, &errMsg);
    if (commitRC != SQLITE_OK) {
        NSString *err = errMsg ? [NSString stringWithUTF8String:errMsg] : @"commit failed";
        if (errMsg) sqlite3_free(errMsg);
        sqlite3_exec(db, "ROLLBACK;", NULL, NULL, NULL);
        sqlite3_close(db);
        if (logOutput) *logOutput = [NSString stringWithFormat:@"SQLite commit error: %@", err];
        return NO;
    }

    sqlite3_exec(db, "PRAGMA wal_checkpoint(TRUNCATE);", NULL, NULL, NULL);
    sqlite3_close(db);

    if (logOutput) {
        *logOutput = [NSString stringWithFormat:@"Cleared %ld SQLite table(s) (backup: %@).",
                      (long)clearedTables, createBackup ? @"items.db.bak" : @"none"];
    }
    return YES;
}

+ (BOOL)deleteItemWithUniqueIdentifier:(NSString *)uniqueIdentifier log:(NSString * _Nullable * _Nullable)logOutput {
    if (![self databaseExists] || uniqueIdentifier.length == 0) {
        if (logOutput) *logOutput = @"Database missing or empty identifier.";
        return NO;
    }

    sqlite3 *db = NULL;
    if (sqlite3_open_v2(kCFUDatabasePath.UTF8String, &db, SQLITE_OPEN_READWRITE, NULL) != SQLITE_OK) {
        NSString *err = db ? [NSString stringWithUTF8String:sqlite3_errmsg(db)] : @"open failed";
        if (db) sqlite3_close(db);
        if (logOutput) *logOutput = [NSString stringWithFormat:@"SQLite open RW error: %@", err];
        return NO;
    }

    NSArray<NSString *> *tables = [self tableNamesInDB:db];
    int totalChanges = 0;

    for (NSString *table in tables) {
        NSArray<NSString *> *cols = [self columnsForTable:table inDB:db];
        NSString *uidCol = [self firstMatchingColumn:@[@"uuid", @"unique_identifier", @"uniqueIdentifier", @"item_id"] inColumns:cols];
        if (!uidCol) continue;

        NSString *sql = [NSString stringWithFormat:@"DELETE FROM \"%@\" WHERE \"%@\" = ?;", table, uidCol];
        sqlite3_stmt *stmt = NULL;
        if (sqlite3_prepare_v2(db, sql.UTF8String, -1, &stmt, NULL) == SQLITE_OK) {
            sqlite3_bind_text(stmt, 1, uniqueIdentifier.UTF8String, -1, SQLITE_TRANSIENT);
            if (sqlite3_step(stmt) == SQLITE_DONE) {
                totalChanges += sqlite3_changes(db);
            }
            sqlite3_finalize(stmt);
        }
    }

    sqlite3_exec(db, "PRAGMA wal_checkpoint(TRUNCATE);", NULL, NULL, NULL);
    sqlite3_close(db);

    if (logOutput) {
        *logOutput = [NSString stringWithFormat:@"SQLite deleted %d row(s) matching '%@'.", totalChanges, uniqueIdentifier];
    }
    return totalChanges > 0;
}

@end
