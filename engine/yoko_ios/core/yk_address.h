#ifndef YOKO_IOS_CORE_YK_ADDRESS_H
#define YOKO_IOS_CORE_YK_ADDRESS_H

#include <string_view>

namespace yoko {

enum class AddressAction { Search, Open, AddHTTP };

// the caller supplies the canonical scheme only when Chromium accepted the URL
inline AddressAction ClassifyAddress(std::string_view input, std::string_view scheme) {
    if (input.empty() || input.find(' ') != input.npos)
        return AddressAction::Search;
    if (scheme == "data" || scheme == "about")
        return AddressAction::Open;

    bool host = input.find('.') != input.npos || input.substr(0, 9) == "localhost";
    if (!host && scheme != "http" && scheme != "https" && scheme != "file")
        return AddressAction::Search;
    if (!scheme.empty() && input.find("://") != input.npos)
        return AddressAction::Open;
    return AddressAction::AddHTTP;
}

}  // namespace yoko

#endif
