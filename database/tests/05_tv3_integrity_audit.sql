-- Read-only audit. Run after the acceptance and concurrency fixtures.
SET NOCOUNT ON;
IF DB_NAME() NOT LIKE 'CineBook[_]Test[_]TV3[_]%' THROW 53200,'Select a disposable TV3 database.',1;
IF NOT EXISTS (SELECT 1 FROM dbo.Bookings) THROW 53200,'Run the sale fixtures first.',1;
IF EXISTS (SELECT 1 FROM dbo.Tickets WHERE Status='CONFIRMED' GROUP BY ShowtimeId,SeatId HAVING COUNT(*)>1)
    THROW 53201,'Duplicate active seat.',1;
IF EXISTS (SELECT 1 FROM dbo.Tickets GROUP BY BookingId,SeatId HAVING COUNT(*)>1)
    THROW 53202,'Repeated seat in a booking.',1;
IF EXISTS (SELECT 1 FROM dbo.Tickets t LEFT JOIN dbo.Bookings b ON b.BookingId=t.BookingId
    LEFT JOIN dbo.ShowtimeSeats s ON s.ShowtimeId=t.ShowtimeId AND s.SeatId=t.SeatId
    WHERE b.BookingId IS NULL OR s.SeatId IS NULL OR t.ShowtimeId<>b.ShowtimeId OR t.Status<>b.Status)
    THROW 53203,'Ticket header, status or inventory mismatch.',1;
IF EXISTS (SELECT 1 FROM dbo.Payments p LEFT JOIN dbo.Bookings b ON b.BookingId=p.BookingId
    WHERE b.BookingId IS NULL OR p.PaymentStatus<>'SUCCESS')
    THROW 53204,'Unexpected ledger posting.',1;
IF EXISTS (SELECT 1 FROM dbo.Bookings b
    OUTER APPLY (SELECT SUM(Price) total FROM dbo.Tickets WHERE BookingId=b.BookingId) t
    OUTER APPLY (SELECT COUNT(CASE WHEN PaymentType='PAYMENT' THEN 1 END) sales,
        COUNT(CASE WHEN PaymentType='REFUND' THEN 1 END) refunds,
        SUM(CASE WHEN PaymentType='PAYMENT' THEN Amount END) gross,
        SUM(CASE WHEN PaymentType='REFUND' THEN Amount END) refunded FROM dbo.Payments WHERE BookingId=b.BookingId) p
    WHERE t.total IS NULL OR p.sales<>1 OR p.gross<>t.total OR
        p.refunds<>CASE WHEN b.Status='CANCELLED' THEN 1 ELSE 0 END OR p.refunded<>p.gross)
    THROW 53205,'Historical tickets and payment or refund disagree.',1;
IF EXISTS (SELECT 1 FROM dbo.Bookings b WHERE NOT EXISTS
    (SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleId=ur.RoleId WHERE ur.UserId=b.CustomerId AND r.RoleCode='CUSTOMER')
    OR (b.StaffId IS NOT NULL AND NOT EXISTS
    (SELECT 1 FROM dbo.UserRoles ur JOIN dbo.Roles r ON r.RoleId=ur.RoleId WHERE ur.UserId=b.StaffId AND r.RoleCode='STAFF')))
    THROW 53206,'Unexpected fixture buyer or seller role.',1;
SELECT COUNT(*) AS Postings,SUM(grossRevenue) AS Gross,SUM(refundAmount) AS Refunded,SUM(netRevenue) AS Net FROM dbo.RevenueLedger;
PRINT 'PASS booking integrity audit';
