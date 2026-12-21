SET QUOTED_IDENTIFIER ON;
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE object_id=OBJECT_ID('dbo.Payments')
               AND name='IX_Payments_TransactionUtc')
    CREATE INDEX IX_Payments_TransactionUtc ON dbo.Payments(TransactionUtc)
    INCLUDE (BookingId,PaymentType,Amount) WHERE PaymentStatus='SUCCESS';
