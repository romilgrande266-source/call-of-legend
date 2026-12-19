#ifndef CALL_LEGENDS_NATIVE_CHECK_H
#define CALL_LEGENDS_NATIVE_CHECK_H

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/string.hpp>

namespace godot {

// Phase 1 check: GDScript can call NativeCheck.new().ping() to confirm the C++ library loaded.
class NativeCheck : public RefCounted {
	GDCLASS(NativeCheck, RefCounted)

protected:
	static void _bind_methods();

public:
	String ping() const;
};

} // namespace godot

#endif // CALL_LEGENDS_NATIVE_CHECK_H
