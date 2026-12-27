#include "yk_address.h"

#include <cassert>

int main() {
    using yoko::AddressAction;
    const struct {
        const char *input;
        const char *scheme;
        AddressAction action;
    } cases[] = {
        {"", "", AddressAction::Search},
        {"word", "", AddressAction::Search},
        {"find site.test", "", AddressAction::Search},
        {"localhost:8080", "localhost", AddressAction::AddHTTP},
        {"site.test/path", "", AddressAction::AddHTTP},
        {"https://host", "https", AddressAction::Open},
        {"file:///tmp/image", "file", AddressAction::Open},
        {"about:blank", "about", AddressAction::Open},
        {"data:,abc", "data", AddressAction::Open},
        {"custom://host", "custom", AddressAction::Search},
        {"custom://site.test", "custom", AddressAction::Open},
        {"bad://site.test", "", AddressAction::AddHTTP},
    };
    for (const auto &item : cases)
        assert(yoko::ClassifyAddress(item.input, item.scheme) == item.action);
}
