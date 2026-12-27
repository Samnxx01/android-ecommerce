enum SalesResource { orders, invoices }

class SalesRecord {
  const SalesRecord({
    required this.id,
    required this.number,
    required this.customer,
    required this.status,
    this.total = '',
    this.invoiceId = '',
    this.cufe = '',
    this.invoiced = false,
    this.canIssue = true,
  });
  final String id, number, customer, status, total, invoiceId, cufe;
  final bool invoiced, canIssue;
}

class SalesPageData {
  const SalesPageData(
    this.rows,
    this.canSubmit, {
    this.total,
    this.environment = '',
  });
  final List<SalesRecord> rows;
  final int? total;
  final bool canSubmit;
  final String environment;
}

abstract interface class InvoicingRepository {
  Future<SalesPageData> list(
    SalesResource resource,
    String view,
    String search,
    int page,
  );
  Future<String> issue(String view, String orderId);
  Future<String> transmit(String view, String invoiceId);
}

class InvoiceAction {
  const InvoiceAction(this.repository);
  final InvoicingRepository repository;

  bool allowed(SalesResource resource, SalesPageData data, SalesRecord row) {
    if (!data.canSubmit || !data.rows.contains(row) || row.id.isEmpty) {
      return false;
    }
    if (resource == SalesResource.orders) {
      return row.canIssue &&
          !row.invoiced &&
          row.invoiceId.isEmpty &&
          row.cufe.isEmpty;
    }
    return const {
      'NOT_REQUESTED',
      'DRAFT',
      'REJECTED',
      'FAILED',
    }.contains(row.status.trim().toUpperCase());
  }

  Future<String> call(
    SalesResource resource,
    String view,
    SalesPageData data,
    SalesRecord row,
  ) {
    if (!allowed(resource, data, row)) {
      throw StateError('Operación no permitida');
    }
    return resource == SalesResource.orders
        ? repository.issue(view, row.id)
        : repository.transmit(view, row.id);
  }
}

class InvoiceEvent {
  const InvoiceEvent(
    this.type,
    this.date,
    this.status,
    this.message,
    this.origin,
  );
  final String type, date, status, message, origin;
}

abstract interface class InvoiceHistory {
  Future<List<InvoiceEvent>> history(String view, String invoiceId, int page);
}
