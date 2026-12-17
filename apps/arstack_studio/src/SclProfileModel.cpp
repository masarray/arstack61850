// SPDX-License-Identifier: GPL-3.0-or-later

#include "SclProfileModel.hpp"

#include "ariec61850/sampled_values/compiled_device_profile.hpp"
#include "ariec61850/sampled_values/m4_three_sv_binary.hpp"
#include "ariec61850/sampled_values/profile_identity.hpp"
#include "ariec61850/sampled_values/esp32p4_profile_support.hpp"
#include "ariec61850/scl/parser.hpp"

#include <QByteArray>
#include <QFile>
#include <QRegularExpression>
#include <QStringList>

#include <algorithm>
#include <array>
#include <cstdint>
#include <filesystem>
#include <span>
#include <limits>
#include <string_view>

namespace {
using ar::iec61850::sampled_values::Esp32P4SvProfileSupport;
using ar::iec61850::sampled_values::Iec61869_9Quantity;
using ar::iec61850::sampled_values::Iec61869_9VariantClass;
using ar::iec61850::sampled_values::SvEngineeringUnit;
using ar::iec61850::sampled_values::SvExactEngineeringScale;
using ar::iec61850::sampled_values::SvPublisherProfile;
using ar::iec61850::sampled_values::SvPublisherProfileCompileContext;
using ar::iec61850::sampled_values::SvPublisherProfileCompiler;
using ar::iec61850::sampled_values::SvProfileFamily;
using ar::iec61850::sampled_values::SvProfileFamilyResolution;
using ar::iec61850::sampled_values::SvSampleCounterPolicy;
using ar::iec61850::sampled_values::SvSampleMode;
using ar::iec61850::sampled_values::classify_esp32p4_sv_profile;
using ar::iec61850::sampled_values::esp32p4_sv_profile_support_name;
using ar::iec61850::sampled_values::sv_profile_family_name;
using ar::iec61850::sampled_values::sv_profile_family_resolution_name;
using ar::iec61850::sampled_values::sv_transport_mode_name;

constexpr std::uint16_t kReferenceCounterModulus = 4000;
constexpr auto kReferenceResource = ":/arstack/templates/arstack_4i4v_9-2le_metadata_lab.scd";
constexpr auto kReferenceSourceName = "ARStack 4I+4V VLAN-0 Metadata Laboratory Reference";

QString qstring(const std::string& value) {
    return QString::fromStdString(value);
}

QStringList qstrings(const std::vector<std::string>& values) {
    QStringList out;
    out.reserve(static_cast<qsizetype>(values.size()));
    for (const auto& value : values) out.push_back(qstring(value));
    return out;
}

QString macText(const std::array<std::uint8_t, 6>& mac) {
    QStringList bytes;
    bytes.reserve(6);
    for (const auto byte : mac) {
        bytes.push_back(QStringLiteral("%1")
            .arg(static_cast<unsigned>(byte), 2, 16, QLatin1Char('0'))
            .toUpper());
    }
    return bytes.join(QLatin1Char(':'));
}

QString sampleModeText(const SvSampleMode mode) {
    switch (mode) {
    case SvSampleMode::samples_per_second: return QStringLiteral("SmpPerSec");
    case SvSampleMode::samples_per_period: return QStringLiteral("SmpPerPeriod");
    case SvSampleMode::seconds_per_sample: return QStringLiteral("SecPerSample");
    default: return QStringLiteral("Unknown");
    }
}

QString profileFamilyText(const SvProfileFamily family) {
    const auto value = sv_profile_family_name(family);
    return QString::fromLatin1(value.data(), static_cast<qsizetype>(value.size()));
}

QString profileFamilyResolutionText(const SvProfileFamilyResolution resolution) {
    const auto value = sv_profile_family_resolution_name(resolution);
    return QString::fromLatin1(value.data(), static_cast<qsizetype>(value.size()));
}

QString counterPolicyText(const SvSampleCounterPolicy policy) {
    switch (policy) {
    case SvSampleCounterPolicy::explicit_modulus: return QStringLiteral("explicit");
    case SvSampleCounterPolicy::candidate_sample_rate_modulus: return QStringLiteral("candidate-rate");
    default: return QStringLiteral("unresolved");
    }
}

QString supportText(const Esp32P4SvProfileSupport support) {
    return QString::fromLatin1(
        esp32p4_sv_profile_support_name(support).data(),
        static_cast<qsizetype>(esp32p4_sv_profile_support_name(support).size()));
}

QString iec61869VariantClassText(const Iec61869_9VariantClass value) {
    return value == Iec61869_9VariantClass::preferred
        ? QStringLiteral("preferred")
        : QStringLiteral("backward-compatible");
}

QString exactScaleText(const SvExactEngineeringScale& scale) {
    if (scale.denominator == 0U) return QStringLiteral("invalid");
    const auto unit = scale.unit == SvEngineeringUnit::ampere
        ? QStringLiteral("A") : QStringLiteral("V");
    const auto value = static_cast<double>(scale.numerator) /
        static_cast<double>(scale.denominator);
    return QStringLiteral("%1 %2/count")
        .arg(QString::number(value, 'g', 8), unit);
}
} // namespace

SclProfileModel::SclProfileModel(QObject* parent) : QAbstractListModel(parent) {}

int SclProfileModel::rowCount(const QModelIndex& parent) const {
    if (parent.isValid()) return 0;
    return static_cast<int>(rows_.size());
}

QVariant SclProfileModel::data(const QModelIndex& index, const int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= rowCount()) return {};
    const auto& row = rows_[static_cast<std::size_t>(index.row())];

    switch (role) {
    case IedRole: return row.ied;
    case ControlRole: return row.control;
    case ControlBlockReferenceRole: return row.controlBlockReference;
    case CompatibilityClassRole: return row.compatibilityClass;
    case DeviceSupportRole: return row.deviceSupport;
    case WarningsRole: return row.warnings;
    case ErrorsRole: return row.errors;
    default: break;
    }

    if (!row.profile.has_value()) return {};
    const auto& p = *row.profile;
    switch (role) {
    case SvIdRole: return qstring(p.sv_id);
    case DestinationMacRole: return macText(p.destination_mac);
    case AppIdRole: return static_cast<int>(p.app_id);
    case PublisherRateRole: {
        const auto frameRate = p.timing.exact_frame_rate_hz();
        return frameRate.has_value()
            ? QVariant::fromValue(static_cast<qulonglong>(*frameRate))
            : QVariant{};
    }
    case PayloadBytesRole: return static_cast<qulonglong>(p.payload_size_bytes);
    case CounterPolicyRole: return counterPolicyText(p.sample_counter_policy);
    case CounterModulusRole:
        return p.sample_counter_modulus.has_value()
            ? QVariant::fromValue(static_cast<int>(*p.sample_counter_modulus))
            : QVariant{};
    default: return {};
    }
}

QHash<int, QByteArray> SclProfileModel::roleNames() const {
    return {
        {IedRole, "ied"},
        {ControlRole, "control"},
        {ControlBlockReferenceRole, "controlBlockReference"},
        {SvIdRole, "svId"},
        {CompatibilityClassRole, "compatibilityClass"},
        {DeviceSupportRole, "deviceSupport"},
        {DestinationMacRole, "destinationMac"},
        {AppIdRole, "appId"},
        {PublisherRateRole, "publisherRate"},
        {PayloadBytesRole, "payloadBytes"},
        {CounterPolicyRole, "counterPolicy"},
        {CounterModulusRole, "counterModulus"},
        {WarningsRole, "warnings"},
        {ErrorsRole, "errors"},
    };
}

QString SclProfileModel::sourceName() const {
    return document_.has_value() ? qstring(document_->source_name) : QString{};
}

QString SclProfileModel::documentStatus() const {
    if (!document_.has_value()) return QStringLiteral("No engineering file loaded");
    if (referenceTemplateActive_) {
        return QStringLiteral("4I+4V VLAN-0 metadata lab · %1 resolved SV stream%2")
            .arg(static_cast<qulonglong>(rows_.size()))
            .arg(rows_.size() == 1U ? QString{} : QStringLiteral("s"));
    }
    return QStringLiteral("%1 resolved SV stream%2")
        .arg(static_cast<qulonglong>(rows_.size()))
        .arg(rows_.size() == 1U ? QString{} : QStringLiteral("s"));
}

QStringList SclProfileModel::documentWarnings() const {
    if (!document_.has_value()) return {};
    QStringList out = qstrings(document_->warnings);
    for (const auto& conflict : document_->conflicts) {
        out.push_back(QStringLiteral("Conflict: %1").arg(qstring(conflict.description)));
    }
    return out;
}

QString SclProfileModel::fatalError() const { return fatalError_; }
int SclProfileModel::selectedIndex() const noexcept { return selectedIndex_; }
bool SclProfileModel::hasProfiles() const noexcept { return !rows_.empty(); }
bool SclProfileModel::referenceTemplateActive() const noexcept { return referenceTemplateActive_; }

bool SclProfileModel::m4DraftSupported() const noexcept {
    // Recomputed only on engineering-source/profile changes, not GUI rendering.
    return !m4BinaryEnvelope_.isEmpty();
}

QByteArray SclProfileModel::m4ConfigurationBinary() const {
    return m4BinaryEnvelope_;
}

QString SclProfileModel::m4ConfigurationHash() const {
    return m4EnvelopeHash_;
}

QVariantList SclProfileModel::m4RosterRows() const {
    QVariantList roster;
    if (!m4DraftSupported()) return roster;
    for (const auto& row : rows_) {
        auto item = profileToVariantMap(*row.profile);
        item.insert(QStringLiteral("ied"), row.ied);
        item.insert(QStringLiteral("controlBlockReference"), row.controlBlockReference);
        roster.push_back(item);
    }
    return roster;
}

QVariantMap SclProfileModel::selectedProfile() const {
    if (selectedIndex_ < 0 || selectedIndex_ >= rowCount()) return {};
    const auto& row = rows_[static_cast<std::size_t>(selectedIndex_)];
    QVariantMap out;
    out.insert(QStringLiteral("compatibilityClass"), row.compatibilityClass);
    out.insert(QStringLiteral("deviceSupport"), row.deviceSupport);
    out.insert(QStringLiteral("warnings"), row.warnings);
    out.insert(QStringLiteral("wireIdentityManual"),
        static_cast<std::size_t>(selectedIndex_) < wireIdentityOverrides_.size() &&
        wireIdentityOverrides_[static_cast<std::size_t>(selectedIndex_)].has_value());
    out.insert(QStringLiteral("errors"), row.errors);
    if (row.profile.has_value()) {
        const auto profileMap = profileToVariantMap(*row.profile);
        for (auto it = profileMap.cbegin(); it != profileMap.cend(); ++it) {
            out.insert(it.key(), it.value());
        }
    }
    return out;
}

void SclProfileModel::installDocument(
    ar::iec61850::scl::SclDocument document,
    const bool referenceTemplate) {
    beginResetModel();
    document_ = std::move(document);
    confirmedCounterModulus_ = referenceTemplate
        ? std::optional<std::uint16_t>{kReferenceCounterModulus}
        : std::nullopt;
    confirmedNominalFrequencyMilliHz_.reset();
    profileFamilies_.assign(
        document_->sampled_values_streams.size(),
        referenceTemplate ? SvProfileFamily::legacy_9_2le
                          : SvProfileFamily::unspecified);
    vlanOverrides_.assign(document_->sampled_values_streams.size(), std::nullopt);
    wireIdentityOverrides_.assign(document_->sampled_values_streams.size(), std::nullopt);
    rows_.clear();
    m4BinaryEnvelope_.clear();
    m4EnvelopeHash_.clear();
    selectedIndex_ = -1;
    fatalError_.clear();
    referenceTemplateActive_ = referenceTemplate;
    endResetModel();
    rebuildRows();
    emit fatalErrorChanged();
    emit sourceChanged();
}

bool SclProfileModel::loadFile(const QUrl& fileUrl) {
    const auto localPath = fileUrl.toLocalFile();
    if (localPath.isEmpty()) {
        fatalError_ = QStringLiteral("Choose a local SCL/CID/SCD/IID file.");
        emit fatalErrorChanged();
        return false;
    }

    try {
        auto loaded = ar::iec61850::scl::SclParser{}.load(
            std::filesystem::path{localPath.toStdWString()});
        installDocument(std::move(loaded), false);
        return true;
    } catch (const std::exception& error) {
        clear();
        fatalError_ = QString::fromUtf8(error.what());
        emit fatalErrorChanged();
        return false;
    }
}

bool SclProfileModel::loadReferenceTemplate() {
    QFile file(QString::fromLatin1(kReferenceResource));
    if (!file.open(QIODevice::ReadOnly)) {
        clear();
        fatalError_ = QStringLiteral("Bundled 4I+4V reference template is unavailable.");
        emit fatalErrorChanged();
        return false;
    }

    const QByteArray xml = file.readAll();
    try {
        auto loaded = ar::iec61850::scl::SclParser{}.parse(
            std::string_view{xml.constData(), static_cast<std::size_t>(xml.size())},
            kReferenceSourceName);
        installDocument(std::move(loaded), true);
        return true;
    } catch (const std::exception& error) {
        clear();
        fatalError_ = QStringLiteral("Built-in reference profile failed validation: %1")
            .arg(QString::fromUtf8(error.what()));
        emit fatalErrorChanged();
        return false;
    }
}

void SclProfileModel::clear() {
    beginResetModel();
    document_.reset();
    confirmedCounterModulus_.reset();
    confirmedNominalFrequencyMilliHz_.reset();
    profileFamilies_.clear();
    vlanOverrides_.clear();
    wireIdentityOverrides_.clear();
    rows_.clear();
    m4BinaryEnvelope_.clear();
    m4EnvelopeHash_.clear();
    selectedIndex_ = -1;
    fatalError_.clear();
    referenceTemplateActive_ = false;
    endResetModel();
    emit selectedIndexChanged();
    emit selectedProfileChanged();
    emit fatalErrorChanged();
    emit sourceChanged();
}

void SclProfileModel::selectStream(const int row) {
    const int normalized = row >= 0 && row < rowCount() ? row : -1;
    if (selectedIndex_ == normalized) return;
    selectedIndex_ = normalized;
    emit selectedIndexChanged();
    emit selectedProfileChanged();
}

bool SclProfileModel::configureSelectedVlan(const bool present, const int vid, const int pcp) {
    if (!document_.has_value() || selectedIndex_ < 0 ||
        selectedIndex_ >= static_cast<int>(vlanOverrides_.size()) ||
        vid < 0 || vid > 4094 || pcp < 0 || pcp > 7) return false;
    const auto index = static_cast<std::size_t>(selectedIndex_);
    if (index >= rows_.size() || !rows_[index].profile.has_value()) return false;
    // Untagged SV must not retain a hidden PCP/VID in the serialized profile.
    const auto normalizedVid = static_cast<std::uint16_t>(present ? vid : 0);
    const auto normalizedPcp = static_cast<std::uint8_t>(present ? pcp : 0);
    const auto& current = *rows_[index].profile;
    if (current.vlan_present == present &&
        current.vlan_id == normalizedVid &&
        current.vlan_priority == normalizedPcp) return true;
    vlanOverrides_[index] = VlanOverride{present, normalizedVid, normalizedPcp};
    rebuildRows();
    return true;
}

bool SclProfileModel::configureSelectedWireIdentity(
    const QString& svId, const QString& destinationMac,
    const QString& appIdHex, const bool vlanPresent,
    const int vlanId, const int vlanPcp) {
    if (!document_.has_value() || selectedIndex_ < 0 ||
        selectedIndex_ >= static_cast<int>(rows_.size()) ||
        vlanId < 0 || vlanId > 4094 || vlanPcp < 0 || vlanPcp > 7) return false;

    const auto index = static_cast<std::size_t>(selectedIndex_);
    if (!rows_[index].profile.has_value() ||
        index >= wireIdentityOverrides_.size() || index >= vlanOverrides_.size()) return false;

    // svID is a bounded IEC VisibleString, not arbitrary UTF-8. Reject
    // control characters, NUL and oversize before updating any profile state.
    static const QRegularExpression svIdPattern(
        QStringLiteral("^[\\x20-\\x7E]{1,95}$"));
    if (!svIdPattern.match(svId).hasMatch()) return false;
    const auto idBytes = svId.toLatin1();

    const QString macTextValue = destinationMac.trimmed();
    static const QRegularExpression macPattern(
        QStringLiteral("^(?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$"));
    if (!macPattern.match(macTextValue).hasMatch()) return false;
    const auto octets = macTextValue.split(QLatin1Char(':'));
    std::array<std::uint8_t, 6> mac{};
    for (std::size_t n = 0; n < mac.size(); ++n) {
        bool ok = false;
        const auto octet = octets.at(static_cast<qsizetype>(n)).toUInt(&ok, 16);
        if (!ok || octet > 255U) return false;
        mac[n] = static_cast<std::uint8_t>(octet);
    }

    QString hex = appIdHex.trimmed();
    if (hex.startsWith(QStringLiteral("0x"), Qt::CaseInsensitive)) hex.remove(0, 2);
    static const QRegularExpression appIdPattern(
        QStringLiteral("^[0-9A-Fa-f]{1,4}$"));
    if (!appIdPattern.match(hex).hasMatch()) return false;
    bool appIdOk = false;
    const auto appId = hex.toUInt(&appIdOk, 16);
    if (!appIdOk || !ar::iec61850::sampled_values::is_valid_sv_app_id(
            static_cast<std::uint16_t>(appId))) return false;

    const auto& current = *rows_[index].profile;
    const bool macValid = current.transport_mode ==
        ar::iec61850::sampled_values::SvTransportMode::multicast
        ? ar::iec61850::sampled_values::is_iec_sv_multicast_mac(mac)
        : ar::iec61850::sampled_values::is_valid_sv_unicast_mac(mac);
    if (!macValid) return false;

    WireIdentityOverride identity{
        std::string{idBytes.constData(), static_cast<std::size_t>(idBytes.size())},
        mac, static_cast<std::uint16_t>(appId)};
    const VlanOverride vlan{
        vlanPresent, static_cast<std::uint16_t>(vlanPresent ? vlanId : 0),
        static_cast<std::uint8_t>(vlanPresent ? vlanPcp : 0)};
    const bool unchanged = current.sv_id == identity.svId &&
        current.destination_mac == identity.destinationMac &&
        current.app_id == identity.appId &&
        current.vlan_present == vlan.present && current.vlan_id == vlan.vid &&
        current.vlan_priority == vlan.pcp;
    if (unchanged) return true;
    // Commit both overrides before a single compile. This produces the
    // exact same V1 binary and M4 stream envelope as the displayed profile.
    wireIdentityOverrides_[index] = std::move(identity);
    vlanOverrides_[index] = vlan;
    rebuildRows();
    return true;
}

bool SclProfileModel::resetSelectedWireIdentity() {
    if (!document_.has_value() || selectedIndex_ < 0 ||
        selectedIndex_ >= static_cast<int>(wireIdentityOverrides_.size()) ||
        selectedIndex_ >= static_cast<int>(vlanOverrides_.size())) return false;
    const auto index = static_cast<std::size_t>(selectedIndex_);
    if (!wireIdentityOverrides_[index].has_value() &&
        !vlanOverrides_[index].has_value()) return true;
    wireIdentityOverrides_[index].reset();
    vlanOverrides_[index].reset();
    rebuildRows();
    return true;
}

bool SclProfileModel::confirmCounterModulus(const int modulus) {
    if (!document_.has_value() || modulus <= 0 || modulus > 65535) return false;
    confirmedCounterModulus_ = static_cast<std::uint16_t>(modulus);
    rebuildRows();
    return true;
}

void SclProfileModel::clearCounterConfirmation() {
    if (!confirmedCounterModulus_.has_value()) return;
    confirmedCounterModulus_.reset();
    rebuildRows();
}

bool SclProfileModel::confirmNominalFrequencyHz(const int frequencyHz) {
    if (!document_.has_value() || frequencyHz <= 0 || frequencyHz > 1000) return false;
    confirmedNominalFrequencyMilliHz_ = static_cast<std::uint32_t>(frequencyHz) * 1000U;
    rebuildRows();
    return true;
}

void SclProfileModel::clearNominalFrequency() {
    if (!confirmedNominalFrequencyMilliHz_.has_value()) return;
    confirmedNominalFrequencyMilliHz_.reset();
    rebuildRows();
}

bool SclProfileModel::selectProfileFamily(const QString& familyKey) {
    if (!document_.has_value() || selectedIndex_ < 0 ||
        selectedIndex_ >= static_cast<int>(profileFamilies_.size())) {
        return false;
    }
    const auto key = familyKey.trimmed().toLower();
    SvProfileFamily selected = SvProfileFamily::unspecified;
    if (key.isEmpty() || key == QStringLiteral("unspecified")) {
        selected = SvProfileFamily::unspecified;
    } else if (key == QStringLiteral("iec61850-9-2")) {
        selected = SvProfileFamily::iec61850_9_2;
    } else if (key == QStringLiteral("9-2le")) {
        selected = SvProfileFamily::legacy_9_2le;
    } else if (key == QStringLiteral("iec61869-9")) {
        selected = SvProfileFamily::iec61869_9;
    } else {
        return false;
    }

    // The built-in reference is an explicitly named 9-2LE compatibility
    // artifact, not a family-detection heuristic.
    if (referenceTemplateActive_ && selected != SvProfileFamily::legacy_9_2le) {
        return false;
    }
    auto& current = profileFamilies_[static_cast<std::size_t>(selectedIndex_)];
    if (current == selected) return true;
    current = selected;
    rebuildRows();
    return true;
}

void SclProfileModel::rebuildRows() {
    if (!document_.has_value()) return;

    const int previousSelection = selectedIndex_;
    beginResetModel();
    rows_.clear();
    rows_.reserve(document_->sampled_values_streams.size());

    for (std::size_t streamIndex = 0U;
         streamIndex < document_->sampled_values_streams.size(); ++streamIndex) {
        const auto& stream = document_->sampled_values_streams[streamIndex];
        SvPublisherProfileCompileContext context;
        context.profile_family = streamIndex < profileFamilies_.size()
            ? profileFamilies_[streamIndex]
            : SvProfileFamily::unspecified;
        context.sample_counter_modulus = confirmedCounterModulus_;
        context.nominal_frequency_millihz = confirmedNominalFrequencyMilliHz_;
        auto compiled = SvPublisherProfileCompiler::compile(stream, context);

        Row row;
        row.ied = qstring(stream.ied_name);
        row.control = qstring(stream.control_name);
        row.controlBlockReference = qstring(stream.control_block_reference);
        row.errors = qstrings(compiled.errors);
        row.warnings = qstrings(compiled.warnings);

        if (!compiled.ok()) {
            row.compatibilityClass = QStringLiteral("C");
            row.deviceSupport = QStringLiteral("blocked");
        } else {
            row.profile = std::move(compiled.profile);
            if (streamIndex < wireIdentityOverrides_.size() &&
                wireIdentityOverrides_[streamIndex].has_value()) {
                const auto& override = *wireIdentityOverrides_[streamIndex];
                row.profile->sv_id = override.svId;
                row.profile->destination_mac = override.destinationMac;
                row.profile->app_id = override.appId;
            }
            if (streamIndex < vlanOverrides_.size() &&
                vlanOverrides_[streamIndex].has_value()) {
                const auto& override = *vlanOverrides_[streamIndex];
                row.profile->vlan_present = override.present;
                row.profile->vlan_id = override.vid;
                row.profile->vlan_priority = override.pcp;
            }
            const auto& profile = *row.profile;
            row.compatibilityClass =
                profile.profile_family_resolution == SvProfileFamilyResolution::resolved &&
                profile.timing.resolved() &&
                profile.sample_counter_policy == SvSampleCounterPolicy::explicit_modulus
                    ? QStringLiteral("A")
                    : QStringLiteral("B");
            row.deviceSupport = supportText(classify_esp32p4_sv_profile(profile));
        }
        rows_.push_back(std::move(row));
    }

    // Compile a bounded ARM3 envelope ONCE per changed SCD/selection.
    // Always derive from the exact individual profiles shown in the UI, so
    // engineer VLAN overrides and selected profile-family are not discarded.
    // No XML reparsing, no separate MU serialization, no GUI-frame allocation.
    m4BinaryEnvelope_.clear();
    m4EnvelopeHash_.clear();
    if (rows_.size() == ar::iec61850::sampled_values::m4_three_sv_capacity) {
        using namespace ar::iec61850::sampled_values;
        std::array<CompiledSvDeviceProfile, m4_three_sv_capacity> profiles{};
        bool valid = true;
        for (std::size_t i = 0; i < m4_three_sv_capacity && valid; ++i) {
            const auto& row = rows_[i];
            if (!row.errors.isEmpty() || !row.profile.has_value() ||
                row.ied.isEmpty() || row.controlBlockReference.isEmpty() ||
                row.compatibilityClass != QStringLiteral("A")) {
                valid = false;
                break;
            }
            // M4.0 is three separately addressed virtual MUs, not three
            // controls accidentally collapsed into a single IED identity.
            for (std::size_t j = 0; j < i; ++j) {
                if (row.ied == rows_[j].ied) {
                    valid = false;
                    break;
                }
            }
            const auto& p = *row.profile;
            if (!valid || classify_esp32p4_sv_profile(p) != Esp32P4SvProfileSupport::ready ||
                p.timing.exact_sample_rate_hz() != std::optional<std::uint32_t>{4000U} ||
                p.timing.exact_frame_rate_hz() != std::optional<std::uint32_t>{4000U} ||
                p.timing.asdus_per_frame != 1U ||
                p.sample_counter_modulus != std::optional<std::uint16_t>{4000U} ||
                !p.asdu_options.sample_synchronized ||
                p.payload_size_bytes != 64U || p.channels.size() != 16U) {
                valid = false;
                break;
            }
            const auto device = compile_esp32p4_device_profile(p);
            if (!device.ok()) { valid = false; break; }
            profiles[i] = *device.profile;
        }
        if (valid) {
            const auto size = M4ThreeSvBinaryCodec::encoded_size(profiles);
            // Firmware MultiSvConfigStore max_record_bytes is under 4096.
            if (size.has_value() && *size > M4ThreeSvBinaryCodec::header_bytes &&
                *size < 4096U &&
                *size <= static_cast<std::size_t>(std::numeric_limits<qsizetype>::max())) {
                QByteArray bytes(static_cast<qsizetype>(*size), '\0');
                auto output = std::span<std::uint8_t>{
                    reinterpret_cast<std::uint8_t*>(bytes.data()), *size};
                const auto encoded = M4ThreeSvBinaryCodec::encode_into(profiles, output);
                if (encoded.success() && encoded.bytes == *size) {
                    const auto hash = sv_binary_profile_identity_hash(
                        std::span<const std::uint8_t>{output});
                    m4EnvelopeHash_ = QString::number(
                        static_cast<qulonglong>(hash), 16).rightJustified(
                            16, QLatin1Char('0')).toUpper();
                    m4BinaryEnvelope_ = std::move(bytes);
                }
            }
        }
    }

    selectedIndex_ = rows_.empty()
        ? -1
        : std::clamp(previousSelection, 0, static_cast<int>(rows_.size()) - 1);
    if (selectedIndex_ < 0 && !rows_.empty()) selectedIndex_ = 0;
    endResetModel();

    emit selectedIndexChanged();
    emit selectedProfileChanged();
    emit sourceChanged();
}

QVariantMap SclProfileModel::profileToVariantMap(const SvPublisherProfile& p) const {
    QVariantMap map;
    map.insert(QStringLiteral("svId"), qstring(p.sv_id));
    map.insert(QStringLiteral("controlBlockReference"), qstring(p.control_block_reference));
    map.insert(QStringLiteral("dataSetReference"), qstring(p.data_set_reference));
    map.insert(QStringLiteral("destinationMac"), macText(p.destination_mac));
    map.insert(QStringLiteral("appId"), static_cast<int>(p.app_id));
    map.insert(QStringLiteral("appIdHex"),
        QStringLiteral("0x%1").arg(p.app_id, 4, 16, QLatin1Char('0')).toUpper());
    map.insert(QStringLiteral("profileFamily"), profileFamilyText(p.profile_family));
    map.insert(QStringLiteral("profileFamilyResolution"),
        profileFamilyResolutionText(p.profile_family_resolution));
    const auto transportMode = sv_transport_mode_name(p.transport_mode);
    map.insert(QStringLiteral("transportMode"),
        QString::fromLatin1(
            transportMode.data(), static_cast<qsizetype>(transportMode.size())));
    map.insert(QStringLiteral("vlanPresent"), p.vlan_present);
    map.insert(QStringLiteral("vlanId"), static_cast<int>(p.vlan_id));
    map.insert(QStringLiteral("vlanPriority"), static_cast<int>(p.vlan_priority));
    map.insert(QStringLiteral("confRev"), static_cast<qulonglong>(p.configuration_revision));
    map.insert(QStringLiteral("sampleRate"), static_cast<qulonglong>(p.timing.configured_sample_rate));
    map.insert(QStringLiteral("sampleMode"), sampleModeText(p.timing.sampling_basis));
    map.insert(QStringLiteral("timingResolved"), p.timing.resolved());
    map.insert(QStringLiteral("nominalFrequencyMilliHz"),
        p.timing.nominal_frequency_millihz.has_value()
            ? QVariant::fromValue(static_cast<qulonglong>(*p.timing.nominal_frequency_millihz))
            : QVariant{});
    map.insert(QStringLiteral("sampleRatePerSecondNumerator"),
        p.timing.samples_per_second.has_value()
            ? QVariant::fromValue(static_cast<qulonglong>(p.timing.samples_per_second->numerator))
            : QVariant{});
    map.insert(QStringLiteral("sampleRatePerSecondDenominator"),
        p.timing.samples_per_second.has_value()
            ? QVariant::fromValue(static_cast<qulonglong>(p.timing.samples_per_second->denominator))
            : QVariant{});
    map.insert(QStringLiteral("frameRateNumerator"),
        p.timing.frames_per_second.has_value()
            ? QVariant::fromValue(static_cast<qulonglong>(p.timing.frames_per_second->numerator))
            : QVariant{});
    map.insert(QStringLiteral("frameRateDenominator"),
        p.timing.frames_per_second.has_value()
            ? QVariant::fromValue(static_cast<qulonglong>(p.timing.frames_per_second->denominator))
            : QVariant{});
    const auto sampleRateHz = p.timing.exact_sample_rate_hz();
    const auto frameRate = p.timing.exact_frame_rate_hz();
    map.insert(QStringLiteral("sampleRateHz"),
        sampleRateHz.has_value()
            ? QVariant::fromValue(static_cast<qulonglong>(*sampleRateHz))
            : QVariant{});
    map.insert(QStringLiteral("frameRateHz"),
        frameRate.has_value()
            ? QVariant::fromValue(static_cast<qulonglong>(*frameRate))
            : QVariant{});
    map.insert(QStringLiteral("publisherRate"),
        frameRate.has_value()
            ? QVariant::fromValue(static_cast<qulonglong>(*frameRate))
            : QVariant{});
    map.insert(QStringLiteral("counterPolicy"), counterPolicyText(p.sample_counter_policy));
    map.insert(QStringLiteral("counterModulus"),
        p.sample_counter_modulus.has_value()
            ? QVariant::fromValue(static_cast<int>(*p.sample_counter_modulus))
            : QVariant{});
    map.insert(QStringLiteral("payloadBytes"), static_cast<qulonglong>(p.payload_size_bytes));
    map.insert(QStringLiteral("nofASDU"), static_cast<int>(p.timing.asdus_per_frame));
    map.insert(QStringLiteral("channelLeafCount"), static_cast<qulonglong>(p.channels.size()));
    map.insert(QStringLiteral("includeDataSet"), p.asdu_options.data_set);
    map.insert(QStringLiteral("includeSampleRate"), p.asdu_options.sample_rate);
    map.insert(QStringLiteral("wireSmpRate"),
        p.asdu_options.sample_rate
            ? QVariant::fromValue(static_cast<qulonglong>(p.timing.configured_sample_rate))
            : QVariant{});
    map.insert(QStringLiteral("wireSmpMod"),
        p.asdu_options.sample_rate
            ? QVariant::fromValue(p.timing.sampling_basis == SvSampleMode::samples_per_period
                ? 0 : p.timing.sampling_basis == SvSampleMode::samples_per_second ? 1 : -1)
            : QVariant{});
    map.insert(QStringLiteral("sampleSynchronizedField"), p.asdu_options.sample_synchronized);

    map.insert(QStringLiteral("iec61869Present"), p.iec61869_9.has_value());
    if (p.iec61869_9.has_value()) {
        const auto& semantic = *p.iec61869_9;
        map.insert(QStringLiteral("iec61869StandardBasis"),
            QStringLiteral("IEC 61869-9:2016"));
        if (semantic.variant.has_value()) {
            const auto& variant = *semantic.variant;
            map.insert(QStringLiteral("iec61869Variant"),
                QString::fromStdString(
                    ar::iec61850::sampled_values::iec61869_9_variant_code(variant)));
            map.insert(QStringLiteral("iec61869VariantClass"),
                iec61869VariantClassText(variant.variant_class));
            map.insert(QStringLiteral("iec61869CurrentCount"),
                static_cast<int>(variant.current_quantity_count));
            map.insert(QStringLiteral("iec61869VoltageCount"),
                static_cast<int>(variant.voltage_quantity_count));
        }
        const auto current = std::find_if(
            semantic.channels.begin(), semantic.channels.end(),
            [](const auto& channel) {
                return channel.quantity == Iec61869_9Quantity::current;
            });
        const auto voltage = std::find_if(
            semantic.channels.begin(), semantic.channels.end(),
            [](const auto& channel) {
                return channel.quantity == Iec61869_9Quantity::voltage;
            });
        if (current != semantic.channels.end()) {
            map.insert(QStringLiteral("iec61869CurrentScale"),
                exactScaleText(current->engineering_scale));
        }
        if (voltage != semantic.channels.end()) {
            map.insert(QStringLiteral("iec61869VoltageScale"),
                exactScaleText(voltage->engineering_scale));
        }
    }
    const auto device = ar::iec61850::sampled_values::compile_esp32p4_device_profile(p);
    if (device.ok()) {
        const auto size = ar::iec61850::sampled_values::SvDeviceProfileBinaryCodec::encoded_size(*device.profile);
        if (size.has_value()) {
            std::vector<std::uint8_t> bytes(*size);
            const auto encoded = ar::iec61850::sampled_values::SvDeviceProfileBinaryCodec::encode_into(*device.profile, bytes);
            if (encoded.success() && encoded.bytes == bytes.size()) {
                map.insert(QStringLiteral("deviceProfileBinary"), QByteArray{
                    reinterpret_cast<const char*>(bytes.data()),
                    static_cast<qsizetype>(bytes.size())});
                map.insert(QStringLiteral("deviceProfileSchema"),
                    static_cast<int>(ar::iec61850::sampled_values::compiled_sv_device_profile_version));
            }
        }
    }
    return map;
}
