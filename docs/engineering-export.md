# Engineering export

QR labels encode `PB:<component id>` only, not credentials or inventory data. Scan with a normal QR reader and paste the ID into inventory search. Print via browser. Vendored MIT QR library from kazuhikoarase/qrcode-generator tree 83b7e8fe3fddd3b0368dbafd6ce56995bd25e3c8; license preserved.

XLSX export writes a standard uncompressed OpenXML workbook with inline text values (no formulas). XLSX import supports sheet1.xml, shared strings and inline cells, stored and deflated ZIP entries, and rejects formulas/oversized entries. Browser-specific compressed XLSX and actual Excel compatibility still need manual acceptance testing. For unusual workbooks export CSV from Excel.
