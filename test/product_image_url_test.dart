import 'package:flutter_test/flutter_test.dart';
import 'package:inventory_plus/logic/product_image_url.dart';

void main() {
  const storageUrl =
      'https://pzotcznujkuzymndluwl.supabase.co/storage/v1/object/public/store_assets/validation';

  test('accepts only public store assets from the configured project', () {
    expect(
      isAllowedProductImageUrl(
        'https://pzotcznujkuzymndluwl.supabase.co/storage/v1/object/public/store_assets/public/shop/products/a.png?v=1',
        storageUrl,
      ),
      isTrue,
    );
    for (final candidate in [
      'https://example.com/a.png',
      'http://pzotcznujkuzymndluwl.supabase.co/storage/v1/object/public/store_assets/a.png',
      'https://pzotcznujkuzymndluwl.supabase.co.evil.test/storage/v1/object/public/store_assets/a.png',
      'https://pzotcznujkuzymndluwl.supabase.co/storage/v1/object/public/another_bucket/a.png',
      'https://pzotcznujkuzymndluwl.supabase.co/storage/v1/object/public/store_assets/',
    ]) {
      expect(isAllowedProductImageUrl(candidate, storageUrl), isFalse);
    }
  });
}
