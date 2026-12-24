
-- NaijaPOS database structure
-- Multi-business support and Row Level Security

create extension if not exists pgcrypto;

-- 1. Businesses
create table public.businesses (
    id uuid primary key default gen_random_uuid(),
    name text not null,
    owner_id uuid not null references auth.users(id),
    created_at timestamptz not null default now(),
    unique (id)
);

-- 2. Business staff and roles
create table public.business_members (
    id uuid primary key default gen_random_uuid(),
    business_id uuid not null references public.businesses(id) on delete cascade,
    user_id uuid not null references auth.users(id) on delete cascade,
    role text not null check (role in ('owner', 'manager', 'cashier', 'stock_clerk')),
    created_at timestamptz not null default now(),
    unique (business_id, user_id)
);

-- Automatically register the business creator as its owner
create or replace function public.add_business_owner()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    insert into public.business_members (business_id, user_id, role)
    values (new.id, new.owner_id, 'owner');
    return new;
end;
$$;

create trigger business_owner_after_insert
after insert on public.businesses
for each row execute function public.add_business_owner();

-- 3. Check whether the signed-in user has a role in a business
create or replace function public.has_business_role(
    p_business_id uuid,
    p_roles text[] default null
)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select exists (
        select 1
        from public.business_members
        where business_id = p_business_id
          and user_id = (select auth.uid())
          and (p_roles is null or role = any(p_roles))
    );
$$;

-- 4. Product categories
create table public.categories (
    id uuid primary key default gen_random_uuid(),
    business_id uuid not null references public.businesses(id) on delete cascade,
    name text not null,
    created_at timestamptz not null default now(),
    unique (business_id, id),
    unique (business_id, name)
);

-- 5. Products and inventory
create table public.products (
    id uuid primary key default gen_random_uuid(),
    business_id uuid not null references public.businesses(id) on delete cascade,
    category_id uuid,
    name text not null,
    barcode text,
    cost_price numeric(12,2) not null default 0 check (cost_price >= 0),
    selling_price numeric(12,2) not null default 0 check (selling_price >= 0),
    quantity numeric(12,2) not null default 0 check (quantity >= 0),
    low_stock_level numeric(12,2) not null default 5 check (low_stock_level >= 0),
    unit text not null default 'piece',
    active boolean not null default true,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),
    unique (business_id, id),
    foreign key (business_id, category_id)
        references public.categories(business_id, id),
    unique (business_id, barcode)
);

-- 6. Sales
create table public.sales (
    id uuid primary key default gen_random_uuid(),
    business_id uuid not null references public.businesses(id) on delete cascade,
    receipt_number text not null,
    cashier_id uuid references auth.users(id),
    subtotal numeric(12,2) not null default 0,
    discount numeric(12,2) not null default 0,
    total numeric(12,2) not null check (total >= 0),
    amount_received numeric(12,2) not null default 0,
    change_amount numeric(12,2) not null default 0,
    payment_method text not null check (payment_method in ('cash', 'transfer', 'pos')),
    status text not null default 'completed' check (status in ('completed', 'voided')),
    client_transaction_id uuid not null,
    created_at timestamptz not null default now(),
    unique (business_id, id),
    unique (business_id, receipt_number),
    unique (business_id, client_transaction_id)
);

-- 7. Items on each sale
create table public.sale_items (
    id uuid primary key default gen_random_uuid(),
    business_id uuid not null,
    sale_id uuid not null,
    product_id uuid not null,
    product_name text not null,
    quantity numeric(12,2) not null check (quantity > 0),
    unit_price numeric(12,2) not null check (unit_price >= 0),
    line_total numeric(12,2) not null check (line_total >= 0),
    foreign key (business_id, sale_id)
        references public.sales(business_id, id) on delete cascade,
    foreign key (business_id, product_id)
        references public.products(business_id, id)
);

-- 8. Stock movements
create table public.stock_movements (
    id uuid primary key default gen_random_uuid(),
    business_id uuid not null,
    product_id uuid not null,
    user_id uuid references auth.users(id),
    movement_type text not null check (
        movement_type in ('received', 'sold', 'damaged', 'adjusted', 'returned')
    ),
    quantity numeric(12,2) not null check (quantity > 0),
    note text,
    created_at timestamptz not null default now(),
    foreign key (business_id, product_id)
        references public.products(business_id, id)
);

-- 9. Business expenses
create table public.expenses (
    id uuid primary key default gen_random_uuid(),
    business_id uuid not null references public.businesses(id) on delete cascade,
    recorded_by uuid references auth.users(id),
    description text not null,
    amount numeric(12,2) not null check (amount > 0),
    expense_date date not null default current_date,
    created_at timestamptz not null default now()
);

-- 10. Indexes for faster searches
create index members_user_idx on public.business_members(user_id);
create index products_business_idx on public.products(business_id);
create index products_barcode_idx on public.products(business_id, barcode);
create index sales_business_date_idx on public.sales(business_id, created_at);
create index sale_items_sale_idx on public.sale_items(business_id, sale_id);
create index stock_movements_product_idx on public.stock_movements(business_id, product_id);
create index expenses_business_date_idx on public.expenses(business_id, expense_date);

-- 11. Enable Row Level Security
alter table public.businesses enable row level security;
alter table public.business_members enable row level security;
alter table public.categories enable row level security;
alter table public.products enable row level security;
alter table public.sales enable row level security;
alter table public.sale_items enable row level security;
alter table public.stock_movements enable row level security;
alter table public.expenses enable row level security;

-- 12. Business access policies
create policy "Members can view their businesses"
on public.businesses for select to authenticated
using (public.has_business_role(id));

create policy "Authenticated users can create businesses"
on public.businesses for insert to authenticated
with check (owner_id = (select auth.uid()));

create policy "Owners and managers can update businesses"
on public.businesses for update to authenticated
using (public.has_business_role(id, array['owner', 'manager']))
with check (public.has_business_role(id, array['owner', 'manager']));

-- 13. Staff access policies
create policy "Members can view business staff"
on public.business_members for select to authenticated
using (
    user_id = (select auth.uid())
    or public.has_business_role(business_id, array['owner', 'manager'])
);

create policy "Owners and managers can add staff"
on public.business_members for insert to authenticated
with check (
    role <> 'owner'
    and public.has_business_role(business_id, array['owner', 'manager'])
);

create policy "Owners and managers can update staff"
on public.business_members for update to authenticated
using (
    role <> 'owner'
    and public.has_business_role(business_id, array['owner', 'manager'])
)
with check (
    role <> 'owner'
    and public.has_business_role(business_id, array['owner', 'manager'])
);

create policy "Owners and managers can remove staff"
on public.business_members for delete to authenticated
using (
    role <> 'owner'
    and public.has_business_role(business_id, array['owner', 'manager'])
);

-- 14. Categories
create policy "Business members can view categories"
on public.categories for select to authenticated
using (public.has_business_role(business_id));

create policy "Owners managers and stock clerks manage categories"
on public.categories for all to authenticated
using (public.has_business_role(business_id, array['owner', 'manager', 'stock_clerk']))
with check (public.has_business_role(business_id, array['owner', 'manager', 'stock_clerk']));

-- 15. Products
create policy "Business members can view products"
on public.products for select to authenticated
using (public.has_business_role(business_id));

create policy "Owners managers and stock clerks manage products"
on public.products for all to authenticated
using (public.has_business_role(business_id, array['owner', 'manager', 'stock_clerk']))
with check (public.has_business_role(business_id, array['owner', 'manager', 'stock_clerk']));

-- 16. Sales
create policy "Business members can view sales"
on public.sales for select to authenticated
using (public.has_business_role(business_id));

create policy "Business members can record sales"
on public.sales for insert to authenticated
with check (
    public.has_business_role(business_id, array['owner', 'manager', 'cashier'])
    and cashier_id = (select auth.uid())
);

create policy "Owners and managers can update sales"
on public.sales for update to authenticated
using (public.has_business_role(business_id, array['owner', 'manager']))
with check (public.has_business_role(business_id, array['owner', 'manager']));

-- 17. Sale items
create policy "Business members can view sale items"
on public.sale_items for select to authenticated
using (public.has_business_role(business_id));

create policy "Business members can add sale items"
on public.sale_items for insert to authenticated
with check (public.has_business_role(business_id, array['owner', 'manager', 'cashier']));

create policy "Owners and managers can update sale items"
on public.sale_items for update to authenticated
using (public.has_business_role(business_id, array['owner', 'manager']))
with check (public.has_business_role(business_id, array['owner', 'manager']));

-- 18. Stock movements
create policy "Business members can view stock movements"
on public.stock_movements for select to authenticated
using (public.has_business_role(business_id));

create policy "Owners managers and stock clerks record stock movements"
on public.stock_movements for insert to authenticated
with check (
    public.has_business_role(business_id, array['owner', 'manager', 'stock_clerk'])
    and user_id = (select auth.uid())
);

-- 19. Expenses
create policy "Owners and managers can view expenses"
on public.expenses for select to authenticated
using (public.has_business_role(business_id, array['owner', 'manager']));

create policy "Owners and managers can record expenses"
on public.expenses for insert to authenticated
with check (
    public.has_business_role(business_id, array['owner', 'manager'])
    and recorded_by = (select auth.uid())
);

create policy "Owners and managers can update expenses"
on public.expenses for update to authenticated
using (public.has_business_role(business_id, array['owner', 'manager']))
with check (public.has_business_role(business_id, array['owner', 'manager']));

-- 20. Allow signed-in users to use the role-checking function
grant execute on function public.has_business_role(uuid, text[]) to authenticated;

