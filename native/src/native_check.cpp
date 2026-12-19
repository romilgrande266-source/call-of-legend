#include "native_check.h"

using namespace godot;

void NativeCheck::_bind_methods() {
	ClassDB::bind_method(D_METHOD("ping"), &NativeCheck::ping);
}

String NativeCheck::ping() const {
	return "native ok";
}
