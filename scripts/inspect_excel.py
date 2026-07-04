import openpyxl

wb = openpyxl.load_workbook(r'E:\ICAO Helper\docx\文件 中文 英文对照表.xlsx', read_only=True)
ws = wb.active
print('Sheet name:', ws.title)
print('Max row:', ws.max_row)
print('Max col:', ws.max_column)
print('--- First 5 rows ---')
for i, row in enumerate(ws.iter_rows(min_row=1, max_row=5, values_only=True)):
    print(f'Row {i+1}: {row}')

print('--- Rows around 10-15 ---')
for i, row in enumerate(ws.iter_rows(min_row=10, max_row=15, values_only=True)):
    print(f'Row {i+10}: {row}')

# Count valid rows (where col A and col D are not empty)
valid_count = 0
empty_rows = []
for i, row in enumerate(ws.iter_rows(min_row=2, values_only=True)):
    a_val = row[0] if len(row) > 0 else None
    d_val = row[3] if len(row) > 3 else None
    if a_val is not None and d_val is not None and str(a_val).strip() != '' and str(d_val).strip() != '':
        valid_count += 1
    else:
        if i + 2 <= 20 or i + 2 >= ws.max_row - 5:
            empty_rows.append((i + 2, row))

print(f'\nValid data rows: {valid_count}')
print(f'Total rows (excl header): {ws.max_row - 1}')

# Check a few empty rows
print('\n--- Sample empty/short rows ---')
count = 0
for i, row in enumerate(ws.iter_rows(min_row=2, values_only=True)):
    a_val = row[0] if len(row) > 0 else None
    d_val = row[3] if len(row) > 3 else None
    if a_val is None or d_val is None or str(a_val).strip() == '' or str(d_val).strip() == '':
        print(f'Row {i+2}: {row}')
        count += 1
        if count >= 5:
            break

# Check level values
levels = set()
for row in ws.iter_rows(min_row=2, values_only=True):
    if len(row) > 2 and row[2] is not None:
        levels.add(row[2])
print(f'\nUnique level values: {sorted(levels)}')

# Check if english text has trailing \n
has_newline = 0
for row in ws.iter_rows(min_row=2, values_only=True):
    if len(row) > 3 and row[3] is not None:
        txt = str(row[3])
        if txt.endswith('\n'):
            has_newline += 1
print(f'Rows with trailing newline in english text: {has_newline}')
