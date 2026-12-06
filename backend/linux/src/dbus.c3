// The part of libdbus the backend uses, mirroring dbus/dbus.h. The functions are loaded at run time from libdbus-1, so
// an app starts where there is none, and only loses what it reads from the desktop over D-Bus.
module qbui_linux::dbus;
import std::os, qbui_linux::logging;

// c3fmt off: c3fmt 0.3.4 does not know `excuse` and indents it
<* libdbus-1 or one of its functions is missing; what was logged. *>
excuse MISSING_DBUS;
// c3fmt on

alias Connection = void;
alias Message = void;
alias Bool = uint;

const CInt BUS_SESSION = 0;
const CInt TYPE_INVALID = 0;
const CInt TYPE_STRING = 's';
const CInt TYPE_UINT32 = 'u';
const CInt TYPE_VARIANT = 'v';
const CInt TYPE_BOOLEAN = 'b';
const CInt TYPE_BYTE = 'y';
const CInt TYPE_OBJECT_PATH = 'o';
const CInt TYPE_ARRAY = 'a';
const CInt TYPE_STRUCT = 'r';
const CInt TYPE_DICT_ENTRY = 'e';
const CInt MESSAGE_TYPE_ERROR = 3;
const uint NAME_FLAG_DO_NOT_QUEUE = 4;
const CInt REQUEST_NAME_REPLY_PRIMARY_OWNER = 1;

struct Error {
	ZString name;
	ZString message;
	uint dummy; // five one-bit fields
	void* padding;
}

// Opaque, 72 bytes on 64-bit systems; kept larger.
struct MessageIter {
	void*[12] opaque;
}

alias PfnErrorInit = fn void(Error*);
alias PfnErrorFree = fn void(Error*);
alias PfnBusGetPrivate = fn Connection*(CInt, Error*);
alias PfnBusAddMatch = fn void(Connection*, ZString, Error*);
alias PfnBusRequestName = fn CInt(Connection*, ZString, uint, Error*);
alias PfnConnectionSetExitOnDisconnect = fn void(Connection*, Bool);
alias PfnConnectionSendWithReplyAndBlock = fn Message*(Connection*, Message*, CInt, Error*);
alias PfnConnectionSend = fn Bool(Connection*, Message*, uint*);
alias PfnConnectionFlush = fn void(Connection*);
alias PfnConnectionGetUnixFd = fn Bool(Connection*, CInt*);
alias PfnConnectionReadWrite = fn Bool(Connection*, CInt);
alias PfnConnectionPopMessage = fn Message*(Connection*);
alias PfnConnectionClose = fn void(Connection*);
alias PfnConnectionUnref = fn void(Connection*);
alias PfnMessageNewMethodCall = fn Message*(ZString, ZString, ZString, ZString);
alias PfnMessageNewMethodReturn = fn Message*(Message*);
alias PfnMessageNewSignal = fn Message*(ZString, ZString, ZString);
alias PfnMessageUnref = fn void(Message*);
alias PfnMessageGetType = fn CInt(Message*);
alias PfnMessageGetPath = fn ZString(Message*);
alias PfnMessageIsSignal = fn Bool(Message*, ZString, ZString);
alias PfnMessageIsMethodCall = fn Bool(Message*, ZString, ZString);
alias PfnMessageIterInit = fn Bool(Message*, MessageIter*);
alias PfnMessageIterInitAppend = fn void(Message*, MessageIter*);
alias PfnMessageIterGetArgType = fn CInt(MessageIter*);
alias PfnMessageIterRecurse = fn void(MessageIter*, MessageIter*);
alias PfnMessageIterNext = fn Bool(MessageIter*);
alias PfnMessageIterGetBasic = fn void(MessageIter*, void*);
alias PfnMessageIterAppendBasic = fn Bool(MessageIter*, CInt, void*);
alias PfnMessageIterOpenContainer = fn Bool(MessageIter*, CInt, ZString, MessageIter*);
alias PfnMessageIterCloseContainer = fn Bool(MessageIter*, MessageIter*);

DylibHandle library @private;
bool loaded @private; // every function was found; a load that failed halfway is tried again
PfnErrorInit error_init;
PfnErrorFree error_free;
PfnBusGetPrivate bus_get_private;
PfnBusAddMatch bus_add_match;
PfnBusRequestName bus_request_name;
PfnConnectionSetExitOnDisconnect connection_set_exit_on_disconnect;
PfnConnectionSendWithReplyAndBlock connection_send_with_reply_and_block;
PfnConnectionSend connection_send;
PfnConnectionFlush connection_flush;
PfnConnectionGetUnixFd connection_get_unix_fd;
PfnConnectionReadWrite connection_read_write;
PfnConnectionPopMessage connection_pop_message;
PfnConnectionClose connection_close;
PfnConnectionUnref connection_unref;
PfnMessageNewMethodCall message_new_method_call;
PfnMessageNewMethodReturn message_new_method_return;
PfnMessageNewSignal message_new_signal;
PfnMessageUnref message_unref;
PfnMessageGetType message_get_type;
PfnMessageGetPath message_get_path;
PfnMessageIsSignal message_is_signal;
PfnMessageIsMethodCall message_is_method_call;
PfnMessageIterInit message_iter_init;
PfnMessageIterInitAppend message_iter_init_append;
PfnMessageIterGetArgType message_iter_get_arg_type;
PfnMessageIterRecurse message_iter_recurse;
PfnMessageIterNext message_iter_next;
PfnMessageIterGetBasic message_iter_get_basic;
PfnMessageIterAppendBasic message_iter_append_basic;
PfnMessageIterOpenContainer message_iter_open_container;
PfnMessageIterCloseContainer message_iter_close_container;

<* Open libdbus-1 and get its functions, once per process. Fails when it or a function is missing. *>
fn void? load() {
	if (loaded) return;
	DylibHandle? handle = os::dlopen_try("libdbus-1.so.3");
	if (catch handle) {
		logging::info("no libdbus-1.so.3 on this system");
		return MISSING_DBUS~;
	}
	library = handle;
	@load(error_init, "dbus_error_init")!;
	@load(error_free, "dbus_error_free")!;
	@load(bus_get_private, "dbus_bus_get_private")!;
	@load(bus_add_match, "dbus_bus_add_match")!;
	@load(bus_request_name, "dbus_bus_request_name")!;
	@load(connection_set_exit_on_disconnect, "dbus_connection_set_exit_on_disconnect")!;
	@load(connection_send_with_reply_and_block, "dbus_connection_send_with_reply_and_block")!;
	@load(connection_send, "dbus_connection_send")!;
	@load(connection_flush, "dbus_connection_flush")!;
	@load(connection_get_unix_fd, "dbus_connection_get_unix_fd")!;
	@load(connection_read_write, "dbus_connection_read_write")!;
	@load(connection_pop_message, "dbus_connection_pop_message")!;
	@load(connection_close, "dbus_connection_close")!;
	@load(connection_unref, "dbus_connection_unref")!;
	@load(message_new_method_call, "dbus_message_new_method_call")!;
	@load(message_new_method_return, "dbus_message_new_method_return")!;
	@load(message_new_signal, "dbus_message_new_signal")!;
	@load(message_unref, "dbus_message_unref")!;
	@load(message_get_type, "dbus_message_get_type")!;
	@load(message_get_path, "dbus_message_get_path")!;
	@load(message_is_signal, "dbus_message_is_signal")!;
	@load(message_is_method_call, "dbus_message_is_method_call")!;
	@load(message_iter_init, "dbus_message_iter_init")!;
	@load(message_iter_init_append, "dbus_message_iter_init_append")!;
	@load(message_iter_get_arg_type, "dbus_message_iter_get_arg_type")!;
	@load(message_iter_recurse, "dbus_message_iter_recurse")!;
	@load(message_iter_next, "dbus_message_iter_next")!;
	@load(message_iter_get_basic, "dbus_message_iter_get_basic")!;
	@load(message_iter_append_basic, "dbus_message_iter_append_basic")!;
	@load(message_iter_open_container, "dbus_message_iter_open_container")!;
	@load(message_iter_close_container, "dbus_message_iter_close_container")!;
	loaded = true;
}

macro void? @load(#function, ZString name) @private {
	void* address = os::dlsym(library, name);
	if (!address) {
		logging::warn("libdbus-1 has no %s", name);
		return MISSING_DBUS~;
	}
	#function = ($Typeof(#function))address;
}
