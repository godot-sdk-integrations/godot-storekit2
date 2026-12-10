#include "godot-storekit2.h"

#include "core/object/class_db.h"

#import "godot_storekit2-Swift.h"

@import StoreKit;

static NSString *fromGodotString(const String &src) {
	return [NSString stringWithUTF8String:src.utf8().get_data()];
}

static String toGodotString(NSString *src) {
	return String::utf8(src.UTF8String);
}

void GodotStoreKit2::_bind_methods() {
	ClassDB::bind_method(D_METHOD("request_product_info", "product_id"), &GodotStoreKit2::request_product_info);
	ClassDB::bind_method(D_METHOD("purchase_product", "product_id", "quantity"), &GodotStoreKit2::purchase_product, DEFVAL(1));
	ClassDB::bind_method(D_METHOD("sync"), &GodotStoreKit2::sync);
	ClassDB::bind_method(D_METHOD("start_listening_purchase_intents"), &GodotStoreKit2::start_listening_purchase_intents);
	ClassDB::bind_method(D_METHOD("stop_listening_purchase_intents"), &GodotStoreKit2::stop_listening_purchase_intents);

	ADD_SIGNAL(MethodInfo("transaction_state_changed", PropertyInfo(Variant::DICTIONARY, "transaction")));
	ADD_SIGNAL(MethodInfo("product_price_received", PropertyInfo(Variant::DICTIONARY, "price")));
	ADD_SIGNAL(MethodInfo("product_info_received", PropertyInfo(Variant::DICTIONARY, "info")));
	ADD_SIGNAL(MethodInfo("synchronized", PropertyInfo(Variant::STRING, "error")));
	ADD_SIGNAL(MethodInfo("purchase_intent_received", PropertyInfo(Variant::DICTIONARY, "intent")));

	BIND_ENUM_CONSTANT(FAILED);
	BIND_ENUM_CONSTANT(REFUNDED);
	BIND_ENUM_CONSTANT(PENDING);
	BIND_ENUM_CONSTANT(DEFERRED);
	BIND_ENUM_CONSTANT(PURCHASED);
	BIND_ENUM_CONSTANT(RESTORED);
	BIND_ENUM_CONSTANT(EXPIRED);
	BIND_ENUM_CONSTANT(CANCELED);
}

Signal GodotStoreKit2::request_product_info(String p_product_id) {
	[proxy getProductInfoWithProductId:fromGodotString(p_product_id) completionHandler:^(ProductInfo *info, NSError *error) {
		Dictionary result;
		if (error) {
			result["error"] = toGodotString(error.userInfo[NSLocalizedDescriptionKey]);
		} else {
			result["error"] = String();
			result["product_id"] = toGodotString(info.productId);
			result["display_name"] = toGodotString(info.displayName);
			result["description"] = toGodotString(info.productDescription);
			result["is_purchased"] = info.isPurchased;
			PriceInfo *priceInfo = info.priceInfo;
			result["currency_value"] = priceInfo.currencyValue;
			result["currency_code"] =  toGodotString(priceInfo.currencyCode);
			result["currency_symbol"] = toGodotString(priceInfo.currencySymbol);
			result["localized_price"] = toGodotString(priceInfo.localizedDisplay);
		}

		call_deferred("emit_signal", "product_info_received", result);
	}];

	return Signal(this, "product_info_received");
}

Signal GodotStoreKit2::purchase_product(String p_product_id, int p_quantity) {;
	[proxy purchaseProductWithProductId:fromGodotString(p_product_id) quantity:p_quantity completionHandler:^(TransactionData *data, NSError *error) {
		Dictionary result;
		// TODO: Always add the product_id (and transaction state).
		// Catch error on Swift, give all info from there
		if (error) {
			result["error"] = toGodotString(error.userInfo[NSLocalizedDescriptionKey]);
		} else{
			result["error"] = toGodotString(data.error);
			result["product_id"] = toGodotString(data.productId);
			result["transaction_state"] = (TransactionState)data.transactionState;
		}

		call_deferred("emit_signal", "transaction_state_changed", result);
	}];

	return Signal(this, "transaction_state_changed");
}

Signal GodotStoreKit2::sync() {
	[proxy restorePurchasesWithCompletionHandler:^(NSError *error) {
		String result;
		if (error) {
			result = toGodotString(error.localizedDescription);
		}

		call_deferred("emit_signal", "synchronized", result);
	}];

	return Signal(this, "synchronized");
}

Signal GodotStoreKit2::start_listening_purchase_intents() {
	[proxy startListeningForPurchaseIntents:^(PurchaseIntentInfo *info) {
		_on_purchase_intent_received(info);
	}];

	return Signal(this, "purchase_intent_received");
}

void GodotStoreKit2::stop_listening_purchase_intents() {
	[proxy stopListeningForPurchaseIntents];
}

void GodotStoreKit2::_on_purchase_intent_received(PurchaseIntentInfo *info) {
	Dictionary result;
	result["product_id"] = toGodotString(info.productId);
	call_deferred("emit_signal", "purchase_intent_received", result);
}

GodotStoreKit2::GodotStoreKit2() {
	proxy = [[GodotStoreKit2Proxy alloc] initWithTransactionCallback:^(TransactionData *data) {
		_on_transaction_state_changed(data);
	}];
}

void GodotStoreKit2::_on_transaction_state_changed(TransactionData *data) {
	Dictionary result;
	result["error"] = toGodotString(data.error);
	result["product_id"] = toGodotString(data.productId);
	result["transaction_state"] = (TransactionState)data.transactionState;

	call_deferred("emit_signal", "transaction_state_changed", result);
}
