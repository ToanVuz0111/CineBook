param(
    [Parameter(Mandatory)] [ValidatePattern('^CineBook_TV4_Bench_[A-Za-z0-9_]+$')] [string]$Source,
    [Parameter(Mandatory)] [ValidatePattern('^[A-Za-z0-9_]+$')] [string]$RuntimeLogin,
    [string]$Server = 'localhost'
)
$ErrorActionPreference = 'Stop'
$tag = [Guid]::NewGuid().ToString('N')
$target = "CineBook_TV4_Restore_$tag"
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$connection = New-Object System.Data.SqlClient.SqlConnection "Server=$Server;Database=master;Integrated Security=true;Encrypt=true;TrustServerCertificate=true"
$connection.Open()
function Literal([string]$s) {return "N'" + $s.Replace("'","''") + "'"}
function ReadTable($sql) {
    $cmd=$connection.CreateCommand()
    $cmd.CommandText=$sql
    $cmd.CommandTimeout=600
    $adapter=New-Object System.Data.SqlClient.SqlDataAdapter $cmd
    $table=New-Object System.Data.DataTable
    try {[void]$adapter.Fill($table); return ,$table} finally {$adapter.Dispose();$cmd.Dispose()}
}
function Snapshot($db) {
    $connection.ChangeDatabase($db)
    $counts=[ordered]@{}
    foreach ($row in (ReadTable "SELECT QUOTENAME(SCHEMA_NAME(schema_id))+'.'+QUOTENAME(name) AS tbl FROM sys.tables ORDER BY name").Rows) {
        $counts[$row.tbl]=(ReadTable "SELECT COUNT_BIG(*) AS n FROM $($row.tbl)").Rows[0].n
    }
    $snapshot=[ordered]@{counts=$counts}
    $snapshot.keysAndIndexes = @((ReadTable "SELECT CONCAT(OBJECT_NAME(object_id),'.',name) AS item FROM sys.indexes WHERE name IS NOT NULL AND OBJECTPROPERTY(object_id,'IsUserTable')=1 ORDER BY item").Rows | ForEach-Object item)
    $snapshot.procedures = @((ReadTable "SELECT name FROM sys.procedures ORDER BY name").Rows | ForEach-Object name)
    $snapshot.foreignKeys = @((ReadTable "SELECT name FROM sys.foreign_keys ORDER BY name").Rows | ForEach-Object name)
    [void](ReadTable "EXECUTE AS LOGIN=$(Literal $RuntimeLogin)")
    try {
        $role=(ReadTable "SELECT IS_ROLEMEMBER('cinebook_app_role') AS app,IS_ROLEMEMBER('db_owner') AS owner,IS_SRVROLEMEMBER('sysadmin') AS admin").Rows[0]
        if ($role.app -ne 1 -or $role.owner -ne 0 -or $role.admin -ne 0) {throw 'Expected limited runtime login'}
        foreach ($q in '01_daily_revenue','02_movie_revenue') {
            $query=Get-Content -Raw "$root/queries/$q.sql"
            $data=ReadTable "DECLARE @FromUtc datetime2(3)='2026-11-30T17:00:00', @ToUtcExclusive datetime2(3)='2026-12-31T17:00:00'; $query"
            $snapshot[$q]=@($data.Rows | ForEach-Object {
                $record=[ordered]@{}
                foreach ($col in $data.Columns) {
                    $v=$_[$col.ColumnName]
                    $record[$col.ColumnName]=if ($v -is [datetime]) {$v.ToString('yyyy-MM-dd')} elseif ($v -isnot [DBNull]) {$v}
                }
                $record
            })
        }
    } finally {[void](ReadTable 'REVERT')}
    $snapshot | ConvertTo-Json -Depth 6 -Compress
}
try {
    $before=Snapshot $Source
    $connection.ChangeDatabase('master')
    $paths=(ReadTable "SELECT CONVERT(nvarchar(4000),SERVERPROPERTY('InstanceDefaultBackupPath')) AS bak, CONVERT(nvarchar(4000),SERVERPROPERTY('InstanceDefaultDataPath')) AS dat, CONVERT(nvarchar(4000),SERVERPROPERTY('InstanceDefaultLogPath')) AS logdir").Rows[0]
    $backup=Join-Path $paths.bak "$target.bak"
    $data=Join-Path $paths.dat "$target.mdf"
    $log=Join-Path $paths.logdir "$target.ldf"
    if ((ReadTable "SELECT DB_ID('$target') AS id").Rows[0].id -isnot [DBNull]) {throw 'Target exists'}
    foreach ($p in $backup,$data,$log) {
        $file=(ReadTable "SELECT * FROM sys.dm_os_file_exists($(Literal $p))").Rows[0]
        if ($file.file_exists -ne 0 -or $file.file_is_a_directory -ne 0 -or $file.parent_directory_exists -ne 1) {throw "Unavailable path: $p"}
    }
    [void](ReadTable "BACKUP DATABASE [$Source] TO DISK=$(Literal $backup) WITH COPY_ONLY,CHECKSUM")
    [void](ReadTable "RESTORE VERIFYONLY FROM DISK=$(Literal $backup) WITH CHECKSUM")
    $files=(ReadTable "RESTORE FILELISTONLY FROM DISK=$(Literal $backup)").Rows
    $d=@($files | Where-Object Type -eq D)
    $l=@($files | Where-Object Type -eq L)
    if ($files.Count -ne 2 -or $d.Count -ne 1 -or $l.Count -ne 1) {throw 'Expected one data and one log file'}
    Write-Output "Backup $backup; MOVE $($d[0].LogicalName) -> $data; MOVE $($l[0].LogicalName) -> $log"
    [void](ReadTable "RESTORE DATABASE [$target] FROM DISK=$(Literal $backup) WITH CHECKSUM, RECOVERY, MOVE $(Literal $d[0].LogicalName) TO $(Literal $data), MOVE $(Literal $l[0].LogicalName) TO $(Literal $log)")
    $issues=ReadTable "DBCC CHECKDB ([$target]) WITH NO_INFOMSGS, ALL_ERRORMSGS, TABLERESULTS"
    if ($issues.Rows.Count) {throw 'DBCC CHECKDB reported errors'}
    $after=Snapshot $target
    if ($before -cne $after) {throw 'Restored snapshot differs from pre-backup source'}
    $summary=$before | ConvertFrom-Json
    Write-Output "PASS $Source -> $target; CHECKDB; full ordered runtime reports; counts for all tables; indexes, foreign keys and procedures"
    $summary.counts | Format-List
    $summary.'02_movie_revenue' | Format-Table
} finally {$connection.Dispose()}
