import 'package:book_lending/core/bidi.dart';
import 'package:book_lending/core/demo.dart';
import 'package:book_lending/core/helpers.dart';
import 'package:book_lending/core/theme.dart';
import 'package:book_lending/core/ui.dart';
import 'package:book_lending/models/models.dart';
import 'package:book_lending/state/store.dart';
import 'package:material_ui/material_ui.dart';

class BooksTab extends StatefulWidget {
  const BooksTab({super.key});
  @override
  State<BooksTab> createState() => _BooksTabState();
}

class _BooksTabState extends State<BooksTab> {
  String q = '';
  String? cat;
  String sort = demoParams()['sort'] ?? 'title';
  bool onlyAvailable = false;

  @override
  void initState() {
    super.initState();
    if (demoParams()['sheet'] == 'sort') {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openSort());
    }
  }

  bool get _filtered => sort != 'title' || onlyAvailable;

  Future<void> _openSort() async {
    final t = store.t;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          void pick(String v) {
            setState(() => sort = v);
            setSheet(() {});
          }

          Widget option(String v, String label) => ListTile(
            minTileHeight: 52,
            title: Text(label),
            trailing: sort == v
                ? const Icon(Icons.check_circle, color: AppColors.brown)
                : const Icon(Icons.circle_outlined, color: AppColors.line),
            onTap: () => pick(v),
          );
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                      child: Text(
                        t('ترتيب وتصفية', 'Sort and filter'),
                        style: Theme.of(ctx).textTheme.titleLarge,
                      ),
                    ),
                    option('title', t('العنوان (أ - ي)', 'Title (A to Z)')),
                    option(
                      'priceAsc',
                      t('السعر: الأقل أولاً', 'Price: low to high'),
                    ),
                    option(
                      'priceDesc',
                      t('السعر: الأعلى أولاً', 'Price: high to low'),
                    ),
                    option(
                      'stock',
                      t('الأكثر توفراً أولاً', 'Most available first'),
                    ),
                    const Divider(),
                    SwitchListTile(
                      value: onlyAvailable,
                      title: Text(t('المتوفر فقط', 'Available only')),
                      onChanged: (v) {
                        setState(() => onlyAvailable = v);
                        setSheet(() {});
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                      child: FilledButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text(t('تم', 'Done')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _chip(String label, bool sel, VoidCallback onTap) => ChoiceChip(
    label: dataText(
      label,
      style: TextStyle(
        color: sel ? Colors.white : AppColors.ink,
        fontWeight: FontWeight.w600,
        fontSize: 13.5,
      ),
    ),
    selected: sel,
    showCheckmark: false,
    selectedColor: AppColors.brown,
    backgroundColor: AppColors.surface,
    side: BorderSide(color: sel ? AppColors.brown : AppColors.line),
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
    onSelected: (_) => onTap(),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => _body(context),
  );

  Widget _body(BuildContext context) {
    final t = store.t;
    final s = q.toLowerCase();
    final res = store.books.where((b) {
      final m =
          s.isEmpty ||
          b.title.toLowerCase().contains(s) ||
          b.category.toLowerCase().contains(s) ||
          b.author.toLowerCase().contains(s);
      return m &&
          (cat == null || b.category == cat) &&
          (!onlyAvailable || b.qty > 0);
    }).toList();
    int byTitle(Book a, Book b) =>
        a.title.toLowerCase().compareTo(b.title.toLowerCase());
    res.sort(switch (sort) {
      'priceAsc' => (
        a,
        b,
      ) => a.price != b.price ? a.price.compareTo(b.price) : byTitle(a, b),
      'priceDesc' => (
        a,
        b,
      ) => a.price != b.price ? b.price.compareTo(a.price) : byTitle(a, b),
      'stock' => (
        a,
        b,
      ) => a.qty != b.qty ? b.qty.compareTo(a.qty) : byTitle(a, b),
      _ => byTitle,
    });
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  onChanged: (v) => setState(() => q = v),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: t(
                      'ابحث باسم الكتاب أو المؤلف أو التصنيف',
                      'Search title, author or category',
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Badge(
                isLabelVisible: _filtered,
                smallSize: 10,
                backgroundColor: AppColors.amber,
                child: IconButton.filledTonal(
                  tooltip: t('ترتيب وتصفية', 'Sort and filter'),
                  style: IconButton.styleFrom(
                    minimumSize: const Size(52, 52),
                    backgroundColor: AppColors.brown.withValues(alpha: .1),
                    foregroundColor: AppColors.brown,
                  ),
                  icon: const Icon(Icons.tune),
                  onPressed: _openSort,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: _chip(
                  t('الكل', 'All'),
                  cat == null,
                  () => setState(() => cat = null),
                ),
              ),
              for (final c in store.categories)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: _chip(c, cat == c, () => setState(() => cat = c)),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              t('${res.length} كتب', '${res.length} books'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        if (store.syncError != null && res.isNotEmpty) syncBanner(),
        Expanded(
          child: res.isEmpty
              ? store.syncError != null
                    ? errorState(store.syncError!, store.refresh)
                    : emptyState(
                        t('لا نتائج', 'No results'),
                        sub: t('جرّب كلمة بحث أخرى', 'Try a different search'),
                        icon: Icons.search_off,
                      )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                  itemCount: res.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => BookTile(res[i]),
                ),
        ),
      ],
    );
  }
}

class BookTile extends StatelessWidget {
  final Book b;
  const BookTile(this.b, {super.key});
  @override
  Widget build(BuildContext context) {
    final t = store.t;
    final stock = b.qty <= 0
        ? t('غير متوفر', 'Unavailable')
        : (b.qty == 1
              ? t('نسخة واحدة', 'Last copy')
              : t('${b.qty} نسخ', '${b.qty} copies'));
    return Semantics(
      button: true,
      label: '${b.title}, ${b.author}, $stock',
      excludeSemantics: true,
      child: Card(
        child: InkWell(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => DetailsPage(b)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bookCover(b, w: 96, radius: 12),
                const SizedBox(width: 16),
                Expanded(
                  // At least cover height; grows when a long title or large text needs more room.
                  // spaceBetween pins the price row to the bottom without measuring intrinsics.
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 128),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            dataText(
                              b.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 2),
                            dataText(
                              b.author,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                tagChip(b.category),
                                if (b.archived) tagChip(t('مؤرشف', 'Archived')),
                              ],
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                priceText(b.price, t('ل.س', 'SYP')),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.brown,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            qtyPill(stock, b.qty),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DetailsPage extends StatefulWidget {
  final Book b;
  const DetailsPage(this.b, {super.key});
  @override
  State<DetailsPage> createState() => _DetailsPageState();
}

class _DetailsPageState extends State<DetailsPage> {
  @override
  void initState() {
    super.initState();
    if (demoParams()['dialog'] == 'delete') {
      WidgetsBinding.instance.addPostFrameCallback((_) => _delete(widget.b));
    }
  }

  Future<void> _delete(Book b) async {
    final t = store.t;
    final nav = Navigator.of(context), msg = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        icon: Center(
          child: tintedIcon(Icons.delete_outline, AppColors.red, size: 26),
        ),
        title: Text(t('حذف الكتاب؟', 'Delete this book?')),
        content: Text(
          t(
            '«${b.title}»: إن كان له طلبات سابقة يُؤرشف بدل الحذف.',
            '"${b.title}": if it has past orders it is archived instead.',
          ),
        ),
        actionsAlignment: MainAxisAlignment.end,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: Text(t('إلغاء', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.red,
              minimumSize: const Size(110, 48),
            ),
            onPressed: () => Navigator.pop(d, true),
            child: Text(t('حذف', 'Delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final r = await store.deleteBook(b.id);
    if (!mounted) return;
    if (r.err != null) {
      msg.showSnackBar(SnackBar(content: Text(r.err!)));
      return;
    }
    msg.showSnackBar(
      SnackBar(
        content: Text(
          r.archived
              ? t(
                  'تمت أرشفة الكتاب (له طلبات سابقة)',
                  'Book archived (it has past orders)',
                )
              : t('تم حذف الكتاب', 'Book deleted'),
        ),
      ),
    );
    nav.pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => _body(context),
  );

  Widget _body(BuildContext context) {
    final t = store.t;
    final b = store.books.firstWhere(
      (x) => x.id == widget.b.id,
      orElse: () => widget.b,
    );
    final u = store.current;
    if (u == null) return const SizedBox.shrink();
    final inCart = cart.any((i) => i.book == b);
    return Scaffold(
      appBar: AppBar(
        title: Text(t('تفاصيل الكتاب', 'Book details')),
        actions: [
          if (u.isOwner) ...[
            IconButton(
              tooltip: t('تعديل', 'Edit'),
              icon: const Icon(Icons.edit_outlined),
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => AddBookPage(editing: b)),
                );
                if (mounted) setState(() {});
              },
            ),
            IconButton(
              tooltip: t('حذف', 'Delete'),
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(b),
            ),
          ],
          if (!u.isOwner)
            IconButton(
              tooltip: t('المفضلة', 'Favorite'),
              icon: Icon(
                store.isFav(b) ? Icons.favorite : Icons.favorite_border,
                color: AppColors.red,
              ),
              onPressed: () async {
                final msg = ScaffoldMessenger.of(context);
                final err = await store.toggleFav(b);
                if (!mounted) return;
                setState(() {});
                if (err != null) msg.showSnackBar(SnackBar(content: Text(err)));
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.cream,
                  AppColors.brownDark.withValues(alpha: .92),
                ],
              ),
            ),
            child: Column(
              children: [
                Container(
                  height: 190,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .28),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: b.coverUrl != null
                        ? Image.network(
                            b.coverUrl!,
                            fit: BoxFit.contain,
                            // Hero is 190 tall; decode at 3x that, not the full remote size.
                            cacheHeight: 190 * 3,
                            errorBuilder: (_, _, _) => Image.asset(
                              catImage(b.category),
                              fit: BoxFit.contain,
                            ),
                          )
                        : Image.asset(
                            catImage(b.category),
                            fit: BoxFit.contain,
                          ),
                  ),
                ),
                const SizedBox(height: 16),
                dataText(
                  b.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 4),
                dataText(
                  b.author,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .9),
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              tagChip(b.category),
              qtyPill(
                b.qty <= 0
                    ? t('غير متوفر', 'Unavailable')
                    : t('المتوفر: ${b.qty}', 'Available: ${b.qty}'),
                b.qty,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: [
                  infoRow(
                    context,
                    Icons.person_outline,
                    t('المؤلف', 'Author'),
                    b.author,
                  ),
                  const Divider(),
                  infoRow(
                    context,
                    Icons.category_outlined,
                    t('التصنيف', 'Category'),
                    b.category,
                  ),
                  const Divider(),
                  infoRow(
                    context,
                    Icons.inventory_2_outlined,
                    t('الكمية المتوفرة', 'Available'),
                    '${b.qty}',
                  ),
                  const Divider(),
                  infoRow(
                    context,
                    Icons.payments_outlined,
                    t('السعر', 'Price'),
                    priceText(b.price, t('ل.س', 'SYP')),
                    valueColor: AppColors.brown,
                    bold: true,
                  ),
                ],
              ),
            ),
          ),
          sectionTitle(context, Icons.notes, t('نبذة', 'About')),
          dataText(
            b.description.isEmpty ? '-' : b.description,
            paragraph: true,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 24),
          if (!u.isOwner)
            FilledButton.icon(
              icon: Icon(inCart ? Icons.check : Icons.add_shopping_cart),
              label: Text(
                inCart
                    ? t('في السلة', 'In cart')
                    : (b.qty <= 0
                          ? t('غير متوفر', 'Unavailable')
                          : t('أضف إلى السلة', 'Add to cart')),
              ),
              onPressed: b.qty <= 0 || inCart
                  ? null
                  : () async {
                      if (cart.length >= 20) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              t(
                                'السلة تحمل 20 كتاباً كحد أقصى',
                                'A cart holds up to 20 books',
                              ),
                            ),
                          ),
                        );
                        return;
                      }
                      final d = await showDatePicker(
                        context: context,
                        helpText: t('موعد الإرجاع', 'Return date'),
                        initialDate: serverDay(14),
                        firstDate: serverDay(1),
                        lastDate: serverDay(120),
                      );
                      if (d != null) {
                        setState(() => cart.add(OrderItem(b, d)));
                        store.cartChanged();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                t('أضيف إلى السلة', 'Added to cart'),
                              ),
                            ),
                          );
                        }
                      }
                    },
            ),
        ],
      ),
    );
  }
}

class FavTab extends StatelessWidget {
  const FavTab({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => _body(context),
  );

  Widget _body(BuildContext context) {
    final f = store.books.where(store.isFav).toList();
    if (f.isEmpty) {
      return emptyState(
        store.t('لا كتب مفضلة', 'No favorites'),
        sub: store.t(
          'اضغط على القلب في صفحة الكتاب لحفظه هنا',
          'Tap the heart on a book to save it here',
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: f.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) => BookTile(f[i]),
    );
  }
}

class AddBookPage extends StatefulWidget {
  /// When set, the page edits this book instead of adding a new one.
  final Book? editing;
  const AddBookPage({super.key, this.editing});
  @override
  State<AddBookPage> createState() => _AddBookPageState();
}

class _AddBookPageState extends State<AddBookPage> {
  final c = List.generate(6, (_) => TextEditingController());
  final searchCtl = TextEditingController();
  List<CatalogResult> results = [];
  List<String> subjects = [];
  String? coverUrl, externalId, searchMsg;
  bool searching = false, saving = false, archived = false;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) {
      c[0].text = e.title;
      c[1].text = e.category;
      c[2].text = e.author;
      c[3].text = '${e.qty}';
      c[4].text = e.price == e.price.roundToDouble()
          ? e.price.toStringAsFixed(0)
          : e.price.toString();
      c[5].text = e.description;
      coverUrl = e.coverUrl;
      archived = e.archived;
    }
  }

  Future<void> _search() async {
    final q = searchCtl.text.trim();
    if (q.length < 2) return;
    setState(() {
      searching = true;
      searchMsg = null;
    });
    try {
      final r = await store.bookRepo.searchCatalog(q);
      results = r.results;
      searchMsg = results.isEmpty
          ? store.t('لا نتائج', 'No results')
          : (r.stale
                ? store.t(
                    'نتائج محفوظة (الخدمة غير متاحة)',
                    'Saved results (service unavailable)',
                  )
                : null);
    } catch (e) {
      results = [];
      searchMsg = store.errText(e);
    }
    if (mounted) setState(() => searching = false);
  }

  void _pick(CatalogResult r) => setState(() {
    c[0].text = r.title;
    c[2].text = r.author;
    c[1].text = r.category;
    c[5].text = r.description;
    coverUrl = r.coverUrl;
    externalId = r.externalId;
    subjects = r.subjects;
    results = [];
  });

  Future<void> _save() async {
    final t = store.t;
    final msg = ScaffoldMessenger.of(context), nav = Navigator.of(context);
    final q = int.tryParse(c[3].text), p = double.tryParse(c[4].text);
    if (c[0].text.trim().isEmpty ||
        c[1].text.trim().isEmpty ||
        c[2].text.trim().isEmpty ||
        q == null ||
        p == null) {
      msg.showSnackBar(
        SnackBar(
          content: Text(
            t('أكمل الحقول بشكل صحيح', 'Fill all fields correctly'),
          ),
        ),
      );
      return;
    }
    setState(() => saving = true);
    final e = widget.editing;
    final err = e != null
        ? await store.updateBook(e.id, {
            'title': c[0].text.trim(),
            'category': c[1].text.trim(),
            'author': c[2].text.trim(),
            'quantity': q,
            'price': p,
            'description': c[5].text.trim(),
            'archived': archived,
          })
        : await store.addBook(
            title: c[0].text.trim(),
            category: c[1].text.trim(),
            author: c[2].text.trim(),
            qty: q,
            price: p,
            description: c[5].text.trim(),
            coverUrl: coverUrl,
            externalId: externalId,
          );
    if (!mounted) return;
    setState(() => saving = false);
    msg.showSnackBar(
      SnackBar(
        content: Text(
          err ??
              (e != null
                  ? t('تم حفظ التعديلات', 'Changes saved')
                  : t('تمت إضافة الكتاب', 'Book added')),
        ),
      ),
    );
    if (err == null) nav.pop();
  }

  @override
  void dispose() {
    for (final x in c) {
      x.dispose();
    }
    searchCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => _body(context),
  );

  Widget _body(BuildContext context) {
    final t = store.t;
    final labels = [
      t('اسم الكتاب', 'Title'),
      t('التصنيف', 'Category'),
      t('اسم المؤلف', 'Author'),
      t('الكمية المتوفرة', 'Quantity'),
      t('السعر', 'Price'),
      t('الوصف', 'Description'),
    ];
    final icons = [
      Icons.title,
      Icons.category_outlined,
      Icons.person_outline,
      Icons.inventory_2_outlined,
      Icons.payments_outlined,
      Icons.notes,
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.editing != null
              ? t('تعديل كتاب', 'Edit book')
              : t('إضافة كتاب', 'Add book'),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.editing == null) ...[
            sectionTitle(
              context,
              Icons.travel_explore,
              t('بحث في Open Library', 'Search Open Library'),
            ),
            TextField(
              controller: searchCtl,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: t('اسم كتاب أو مؤلف', 'Book or author'),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: searching
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : IconButton(
                        tooltip: t('بحث', 'Search'),
                        icon: const Icon(Icons.arrow_forward),
                        onPressed: _search,
                      ),
              ),
            ),
            if (searchMsg != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  searchMsg!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            for (final r in results)
              Card(
                margin: const EdgeInsets.only(top: 8),
                child: ListTile(
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      width: 36,
                      height: 48,
                      child: r.coverUrl == null
                          ? const Icon(Icons.menu_book)
                          : Image.network(
                              r.coverUrl!,
                              fit: BoxFit.cover,
                              // Decode near the 36x48 slot: 3x the largest pixel ratio.
                              cacheWidth: 36 * 3,
                              cacheHeight: 48 * 3,
                              errorBuilder: (_, _, _) =>
                                  const Icon(Icons.menu_book),
                            ),
                    ),
                  ),
                  title: dataText(
                    r.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: dataText(
                    '${r.author}${r.year != null ? '  ·  ${r.year}' : ''}',
                  ),
                  onTap: () => _pick(r),
                ),
              ),
            const Divider(height: 32),
          ],
          if (coverUrl != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      coverUrl!,
                      width: 48,
                      height: 64,
                      fit: BoxFit.cover,
                      // Decode near the 48x64 preview: 3x the largest pixel ratio.
                      cacheWidth: 48 * 3,
                      cacheHeight: 64 * 3,
                      errorBuilder: (_, _, _) =>
                          const SizedBox(width: 48, height: 64),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      t(
                        'تم ملء البيانات من Open Library. عدّلها أو أضف الكمية والسعر.',
                        'Filled from Open Library. Edit it, then add quantity and price.',
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          for (var i = 0; i < 6; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                controller: c[i],
                maxLines: i == 5 ? 3 : 1,
                maxLength: i == 5 ? 2000 : null,
                keyboardType: i == 3 || i == 4 ? TextInputType.number : null,
                decoration: InputDecoration(
                  labelText: labels[i],
                  prefixIcon: Icon(icons[i]),
                ),
              ),
            ),
          if (subjects.isNotEmpty)
            Wrap(
              spacing: 6,
              children: [
                for (final s in subjects.take(5))
                  ActionChip(
                    label: Text(s),
                    onPressed: () => setState(() => c[1].text = s),
                  ),
              ],
            ),
          if (widget.editing != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: archived,
              onChanged: (v) => setState(() => archived = v),
              title: Text(
                t('مؤرشف (مخفي عن القرّاء)', 'Archived (hidden from readers)'),
                style: const TextStyle(fontSize: 14),
              ),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            icon: const Icon(Icons.check),
            onPressed: saving ? null : _save,
            label: Text(t('حفظ', 'Save')),
          ),
        ],
      ),
    );
  }
}
