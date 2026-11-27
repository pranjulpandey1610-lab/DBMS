# Output / Result Sheet — Experiment 7 (`output_ex7`)

Execution output from `psql -d dbms_lab -v ON_ERROR_STOP=1 -f experiments/code_ex7.sql` on PostgreSQL 16.15.

## 1. Unnormalized Form (`sales_unf`)

| order_id | order_date | customer_name | customer_city | salesperson_name | product_names | quantities |
| ---: | --- | --- | --- | --- | --- | --- |
| 1001 | 2025-01-10 | Aarav Sharma | Mumbai | Riya Verma | Laptop Pro 14,Wireless Mouse | 1,2 |
| 1002 | 2025-01-11 | Diya Patel | Ahmedabad | Kabir Joshi | 4K Monitor 27 | 2 |
| 1003 | 2025-01-12 | Aarav Sharma | Mumbai | Neha Kapoor | Wireless Mouse,Mechanical Keyboard | 1,1 |
| 1004 | 2025-01-14 | Vikram Nair | Pune | Riya Verma | Laptop Pro 14,USB-C Hub | 1,3 |
| 1005 | 2025-01-15 | Meera Iyer | Bengaluru | Arjun Menon | 4K Monitor 27,Mechanical Keyboard,USB-C Hub | 1,2,1 |

## 2. First Normal Form (`sales_1nf`)

| order_id | product_id | customer_name | customer_city | salesperson_name | product_name | category_name | quantity | unit_price |
| ---: | ---: | --- | --- | --- | --- | --- | ---: | ---: |
| 1001 | 1 | Aarav Sharma | Mumbai | Riya Verma | Laptop Pro 14 | Computers | 1 | 75000.00 |
| 1001 | 2 | Aarav Sharma | Mumbai | Riya Verma | Wireless Mouse | Accessories | 2 | 1200.00 |
| 1002 | 3 | Diya Patel | Ahmedabad | Kabir Joshi | 4K Monitor 27 | Computers | 2 | 28000.00 |
| 1003 | 2 | Aarav Sharma | Mumbai | Neha Kapoor | Wireless Mouse | Accessories | 1 | 1200.00 |
| 1003 | 4 | Aarav Sharma | Mumbai | Neha Kapoor | Mechanical Keyboard | Accessories | 1 | 4500.00 |
| 1004 | 1 | Vikram Nair | Pune | Riya Verma | Laptop Pro 14 | Computers | 1 | 75000.00 |
| 1004 | 5 | Vikram Nair | Pune | Riya Verma | USB-C Hub | Accessories | 3 | 2500.00 |
| 1005 | 3 | Meera Iyer | Bengaluru | Arjun Menon | 4K Monitor 27 | Computers | 1 | 28000.00 |
| 1005 | 4 | Meera Iyer | Bengaluru | Arjun Menon | Mechanical Keyboard | Accessories | 2 | 4500.00 |
| 1005 | 5 | Meera Iyer | Bengaluru | Arjun Menon | USB-C Hub | Accessories | 1 | 2500.00 |

## 3. Functional Dependency (FD) Verification on 1NF

| Functional Dependency | Violations |
| --- | ---: |
| `FD2: order_id -> order_date, customer_id, salesperson_id` | 0 |
| `FD3: customer_id -> customer_name, customer_email, customer_city` | 0 |
| `FD4: customer_city -> customer_state` | 0 |
| `FD5: product_id -> product_name, category_id, unit_price` | 0 |
| `FD6: category_id -> category_name` | 0 |
| `FD7: salesperson_id -> salesperson_name` | 0 |

## 4. 2NF and 3NF Decomposed Table Row Counts

### 2NF Tables
| table_name | row_count |
| --- | ---: |
| `orders_2nf` | 5 |
| `products_2nf` | 5 |
| `order_items_2nf` | 10 |

### 3NF Tables
| table_name | row_count |
| --- | ---: |
| `cities_3nf` | 4 |
| `customers_3nf` | 4 |
| `salespersons_3nf` | 4 |
| `categories_3nf` | 2 |
| `products_3nf` | 5 |
| `orders_3nf` | 5 |
| `order_items_3nf` | 10 |

## 5. Lossless Join Verification

### 3NF Sales Reconstruction
| original_1nf_rows | reconstructed_rows | missing_rows | spurious_rows |
| ---: | ---: | ---: | ---: |
| 10 | 10 | 0 | 0 |

### BCNF Territory Reconstruction (`sales_territory_3nf` -> `salesperson_category_bcnf` ⋈ `city_salesperson_bcnf`)
| original_territory_rows | reconstructed_rows | missing_rows | spurious_rows |
| ---: | ---: | ---: | ---: |
| 5 | 5 | 0 | 0 |

## 6. Dependency Preservation Verification (3NF)

| Functional Dependency | Enforced In | Violations |
| --- | --- | ---: |
| `FD1 (order_id, product_id) -> quantity` | `order_items_3nf (PK)` | 0 |
| `FD2 order_id -> order_date, customer_id, salesperson_id` | `orders_3nf (PK)` | 0 |
| `FD3 customer_id -> customer_name, customer_email, customer_city` | `customers_3nf (PK)` | 0 |
| `FD4 customer_city -> customer_state` | `cities_3nf (PK)` | 0 |
| `FD5 product_id -> product_name, category_id, unit_price` | `products_3nf (PK)` | 0 |
| `FD6 category_id -> category_name` | `categories_3nf (PK)` | 0 |
| `FD7 salesperson_id -> salesperson_name` | `salespersons_3nf (PK)` | 0 |
