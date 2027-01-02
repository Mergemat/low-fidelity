#pragma once
#include <juce_audio_processors/juce_audio_processors.h>

// MUD creates one program per editor. Only the topmost canvas owns an
// interactive child. Its siblings pass the two pitch observations through.
namespace mud::host {
class Processor;

class CanvasProgram final : public juce::Component, private juce::KeyListener {
    using Graphics = juce::Graphics;
    using Colour = juce::Colour;
    using String = juce::String;
    using Box = juce::Rectangle<float>;
    using ComponentRef = juce::Component::SafePointer<juce::Component>;

    // Design coordinate space matching PitchPlease/src/view.blood.
    static constexpr float designWidth = 1184.f;
    static constexpr float designHeight = 730.f;

    // Indices follow the existing host parameter order in plugin.blood.
    enum Parameter {
        glide = 1, root, scale, range, tracking, humanize, reference,
        link, edited, firstMask, freedom = 16, vibrato, transpose,
        formant, midi, power, tolerance, transition, mode
    };

    // Handler IDs follow the canvas/button bindings in view.blood.
    enum Handler {
        tapPitch = 1,
        tapTarget = 2,
        tapCents = 3,
        menuBase = 10,
        noteBase = 20,
    };

    // Custom shader uniform slots shared with Panel.wgsl and Veil.wgsl.
    enum UniformSlot {
        uniformPitch = 0,
        uniformCents = 1,
        uniformTarget = 2,
        uniformFluidRetune = 3,
        uniformFluidHumanize = 6,
        uniformFluidFreedom = 9,
        uniformRetuneTurn = 12,
    };

    // Menu order matches menuBase + 0..5 in view.blood.
    enum class Menu { none = -1, ranges = 0, settings, modes, presets, keys, scales };
    enum class Drag { none, retune, tracking };

    static constexpr int firstNote = 24; // C1
    static constexpr int numOctaves = 6;
    static constexpr int numKeys = 12 * numOctaves;
    static constexpr int sharpMask = 0x54A; // C#, D#, F#, G#, A#
    static constexpr double log91 = 4.51085950651685; // ln(1 + 180 / 2)
    static constexpr double invLog91 = 1.0 / log91;

    static constexpr const char* noteLetters[12] = {
        "C", "C", "D", "D", "E", "F", "F", "G", "G", "A", "A", "B"
    };
    static constexpr const char* noteDisplay[12] = {
        "C", "C\xe2\x99\xaf", "D", "D\xe2\x99\xaf", "E", "F",
        "F\xe2\x99\xaf", "G", "G\xe2\x99\xaf", "A", "A\xe2\x99\xaf", "B"
    };
    static constexpr const char* octaveLabels[numOctaves] = {
        "C1", "C2", "C3", "C4", "C5", "C6"
    };
    static constexpr const char* rangeNames[4] = {
        "Auto", "Bass / Baritone", "Tenor / Alto", "Soprano"
    };
    static constexpr const char* modeNames[3] = {
        "Live", "Low Latency", "Studio"
    };
    static constexpr const char* modeLatencies[3] = {
        "0 ms", "3.5 ms", "50 ms"
    };
    static constexpr const char* scaleNames[4] = {
        "Chromatic", "Major", "Minor", "Pentatonic"
    };
    static constexpr int scaleMasks[4] = { 4095, 2741, 1453, 661 };
    static constexpr const char* rulerLabels[11] = {
        "-100", "-80", "-60", "-40", "-20", "0", "+20", "+40", "+60", "+80", "+100"
    };

    // Single source of truth for UI colors.
    struct Palette {
        static inline const Colour ink{0xff101114};
        static inline const Colour white{0xfff2f3f5};
        static inline const Colour accent{0xffb1c6ff};
        static inline const Colour sub{0xffaaaeb9};
        static inline const Colour gearIdle{0xffd3d6df};
        static inline const Colour voiceWell{0xff101115};
        static inline const Colour midiVeil{0x99141519};
        static inline const Colour keyNaturalOn{0xff454850};
        static inline const Colour keyNaturalOff{0xff292b31};
        static inline const Colour keySharpOn{0xff0b0c0f};
        static inline const Colour keySharpOff{0xff17181c};
        static inline const Colour keyOctaveOn{0xffd0d3db};
        static inline const Colour keyOctaveOff{0xff9194a0};
        static inline const Colour keyOffDash{0xff7b7f89};
        static inline const Colour keyDitherDark{0xff42506a};
        static inline const Colour menuShadow{0x57000000};
        static inline const Colour menuBg{0xff202127};
        static inline const Colour menuSelected{0xff30394f};
        static inline const Colour menuHover{0xff292b32};
        static inline const Colour sliderTrack{0xff444752};
    };

    // Design-space hit and clip regions (single source of truth).
    struct Layout {
        static inline const Box retuneDial{12.f, 117.f, 221.f, 255.f};
        static inline const Box trackingValue{1060.f, 80.f, 96.f, 34.f};
        static inline const Box referenceValue{1044.f, 186.f, 84.f, 36.f};
        static inline const Box trackingSlider{892.f, 115.f, 267.f, 28.f};
        static inline const Box refDecrement{1014.f, 186.f, 30.f, 36.f};
        static inline const Box refIncrement{1128.f, 186.f, 36.f, 36.f};

        static inline const Box headerArea{520.f, 0.f, 520.f, 74.f};
        static inline const Box leftPanelArea{0.f, 74.f, 400.f, 490.f};
        static inline const Box pitchReadout{664.f, 174.f, 256.f, 208.f};
        static inline const Box rulerArea{400.f, 524.f, 784.f, 40.f};
        static inline const Box keyBarArea{16.f, 568.f, 1160.f, 52.f};
        static inline const Box keyboardArea{22.f, 621.f, 1140.f, 94.f};
    };

    // Cached base typefaces so paint() never repeats font-name lookups.
    struct Fonts {
        juce::Font sansPlain;
        juce::Font sansBold;
        juce::Font monoPlain;
        juce::Font monoBold;

        static juce::Font make(bool bold, bool mono) {
            auto options = juce::FontOptions(16.f, bold ? juce::Font::bold : juce::Font::plain);
            if (mono) options = options.withName(juce::Font::getDefaultMonospacedFontName());
           #if JUCE_MAC
            else options = options.withName("Helvetica Neue");
           #endif
            return juce::Font(options.withKerningFactor(mono ? -.045f : bold ? -.02f : 0.f));
        }

        Fonts()
            : sansPlain(make(false, false)),
              sansBold(make(true, false)),
              monoPlain(make(false, true)),
              monoBold(make(true, true)) {}

        juce::Font get(float height, bool bold, bool mono = false) const {
            const auto& base = mono ? (bold ? monoBold : monoPlain)
                                    : (bold ? sansBold : sansPlain);
            return base.withHeight(height);
        }
    };

    // Two coupled masses. The pointer goes directly to its target while
    // friction drags the outer film and a slower, heavier core along.
    struct Fluid {
        double film = 0.;
        double core = 0.;
        double filmSpeed = 0.;
        double coreSpeed = 0.;
        bool ready = false;

        template<class Canvas>
        void advance(Canvas& c, int slot, double angle) {
            if (!ready) {
                film = core = angle;
                ready = true;
            }
            const bool settled = std::abs(angle - film) < 1e-5
                              && std::abs(film - core) < 1e-5
                              && std::abs(filmSpeed) < 1e-5
                              && std::abs(coreSpeed) < 1e-5;
            if (settled) {
                film = core = angle;
                filmSpeed = coreSpeed = 0.;
                c.uniform(slot, film);
                c.uniform(slot + 1, core);
                c.uniform(slot + 2, 0.);
                return;
            }

            const double elapsed = std::clamp(c.dt, 0., .1);
            const int steps = std::max(1, int(std::ceil(elapsed * 120.)));
            const double dt = elapsed / steps;
            for (int i = 0; i < steps; ++i) {
                const double torque = 93. * (film - core) + 6. * (filmSpeed - coreSpeed);
                filmSpeed += dt * (290. * (angle - film) - 23. * filmSpeed - .22 * torque);
                coreSpeed += dt * (torque - 5. * coreSpeed);
                film += dt * filmSpeed;
                core += dt * coreSpeed;
            }
            c.uniform(slot, film);
            c.uniform(slot + 1, core);
            c.uniform(slot + 2, std::tanh(.18 * coreSpeed + .8 * (film - core)));
        }
    };

    // All selectors use the same row geometry, hit testing and focus path.
    // Multi-column menus can stay clear of the pitch readout.
    struct Popup {
        float x = 0.f;
        float y = 0.f;
        float columnWidth = 0.f;
        int columns = 1;
        int count = 0;
        float customHeight = 0.f;

        static constexpr float rowHeight = 38.f;
        static constexpr float inset = 7.f;

        float height() const {
            return customHeight > 0.f
                ? customHeight
                : 2.f * inset + rowHeight * ((count + columns - 1) / std::max(1, columns));
        }

        Box bounds() const { return {x, y, columnWidth * columns + 2.f * inset, height()}; }

        Box item(int index) const {
            return {
                x + inset + columnWidth * (index % columns),
                y + inset + rowHeight * (index / columns),
                columnWidth,
                rowHeight
            };
        }

        int at(juce::Point<float> p) const {
            for (int i = 0; i < count; ++i)
                if (item(i).contains(p)) return i;
            return -1;
        }
    };

    // Only the dial is logarithmic. Host values and presets stay in ms.
    // A 2 ms knee gives 0-10 ms just under 40% of the 270 degree sweep.
    static double turnFor(double ms) { return 1. - std::log1p(ms * .5) * invLog91; }
    static int msFor(double turn) { return juce::roundToInt(2. * std::expm1((1. - turn) * log91)); }
    static constexpr bool isSharp(int pitchClass) { return ((sharpMask >> pitchClass) & 1) != 0; }
    static String noteName(int pitchClass) { return String::fromUTF8(noteDisplay[std::clamp(pitchClass, 0, 11)]); }

    // Precomputed static gear vector and Bayer-dithered lit key tile.
    static juce::Path makeGearPath() {
        juce::Path gear;
        for (int i = 0; i < 24; ++i) {
            const float angle = juce::MathConstants<float>::twoPi * (i - .5f) / 24.f;
            const float r = (i % 4 < 2) ? 10.f : 8.f;
            const float x = 1013.f + r * std::sin(angle);
            const float y = 37.f - r * std::cos(angle);
            if (i == 0) gear.startNewSubPath(x, y);
            else gear.lineTo(x, y);
        }
        gear.closeSubPath();
        gear.addEllipse(1009.5f, 33.5f, 7.f, 7.f);
        return gear;
    }

    static juce::Image makeKeyLight() {
        constexpr int bayer[16] = {0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5};
        juce::Image tile(juce::Image::RGB, 4, 96, false);
        for (int y = 0; y < tile.getHeight(); ++y)
            for (int x = 0; x < 4; ++x)
                tile.setPixelAt(x, y, y + 3 > 2 * bayer[4 * (y & 3) + x] ? Palette::accent : Palette::keyDitherDark);
        return tile;
    }

    // State.
    Menu menu = Menu::none;
    std::array<int, mode + 1> values {};
    double pitch = 0.;
    double target = 0.;
    double cents = 0.;
    double silence = 0.;
    int displayedCents = 0;
    bool pitchChanged = false;
    int cursor = -1;

    std::function<double(int)> get;
    std::function<void(int, int)> set;
    std::function<void(int, int)> drag;
    std::function<void()> finishDrag;
    juce::AudioProcessor* processor = nullptr;
    std::unique_ptr<juce::FileChooser> chooser;

    Drag dragging = Drag::none;
    juce::Point<float> lastDragPos;
    bool moved = false;
    bool vertical = true;
    double retuneTurn = 0.;

    std::array<Fluid, 3> fluids {};
    ComponentRef glideControl;
    std::array<ComponentRef, 9> observedKnobs {};
    std::array<ComponentRef, numKeys> piano {};

    const Fonts fonts {};
    const juce::Path gearPath = makeGearPath();
    const juce::Image keyLight = makeKeyLight();

    int signature() const { return 1 + values[root] + 12 * values[scale]; }

    int mask(int row) const {
        if (values[edited] == signature()) return values[firstMask + row];
        const int s = std::clamp(values[scale], 0, 3);
        const int r = std::clamp(values[root], 0, 11);
        const int rotated = scaleMasks[s] << r;
        return (rotated & 4095) | (rotated >> 12);
    }

    template<class Canvas>
    void editNote(Canvas& c, int index) {
        const int octave = index / 12;
        const int bit = 1 << (index % 12);
        // Linking never discards existing octave edits. A click sets just
        // this pitch class to the new state of the clicked key in each row.
        const bool clear = (mask(octave) & bit) != 0;
        for (int row = 0; row < numOctaves; ++row) {
            int bits = mask(row);
            if (values[link] || row == octave) bits = clear ? (bits & ~bit) : (bits | bit);
            if (bits != values[firstMask + row]) c.set(firstMask + row, bits);
        }
        c.set(edited, signature());
    }

    juce::Component* control(const String& id) const {
        auto* canvas = getParentComponent();
        auto* editor = canvas ? canvas->getParentComponent() : nullptr;
        return editor ? editor->findChildWithID(id) : nullptr;
    }

    void syncControls() {
        const bool settingsOpen = menu == Menu::settings;
        for (auto id : {"tracking", "reference"})
            if (auto* knob = control(id)) knob->setVisible(settingsOpen);

        // MUD draws the values separately. Remove the transparent hit regions
        // too, since the host can dispatch a drag to a disabled component.
        const bool scaleActive = !values[midi];
        for (auto id : {"root", "scale", "link", "tolerance", "reset"})
            if (auto* item = control(id)) item->setVisible(scaleActive);
        for (auto& note : piano)
            if (note) note->setVisible(scaleActive);
    }

    Popup popup() const {
        Popup box {};
        switch (menu) {
            case Menu::presets:  return {222.f, 69.f, 241.f, 1, processor->getNumPrograms() + 2};
            case Menu::ranges:   return {528.f, 69.f, 208.f, 1, 4};
            case Menu::modes:    return {778.f, 69.f, 220.f, 1, 3};
            case Menu::settings: return {879.f, 69.f, 279.f, 1, 0, 164.f};
            case Menu::keys:     box = {16.f, 0.f, 78.f, 3, 12}; break;
            case Menu::scales:   box = {148.f, 0.f, 176.f, 1, 4}; break;
            case Menu::none:     return {};
        }
        box.y = 566.f - box.height();
        return box;
    }

    String itemName(int i) const {
        switch (menu) {
            case Menu::presets:
                if (i < processor->getNumPrograms()) return processor->getProgramName(i);
                return i == processor->getNumPrograms() ? "Open preset..." : "Save preset as...";
            case Menu::ranges:   return rangeNames[i];
            case Menu::modes:    return modeNames[i];
            case Menu::keys:     return noteName(i);
            case Menu::scales:   return scaleNames[i];
            case Menu::settings:
            case Menu::none:     return {};
        }
        return {};
    }

    template<class Engine = Processor>
    int selection() const {
        switch (menu) {
            case Menu::presets: {
                const int i = processor->getCurrentProgram();
                const auto label = static_cast<Engine*>(processor)->presetLabel();
                const auto name = processor->getProgramName(i);
                return (label == name || label == name + " *") ? i : -1;
            }
            case Menu::ranges:   return values[range];
            case Menu::modes:    return values[mode];
            case Menu::keys:     return values[root];
            case Menu::scales:   return values[scale];
            case Menu::settings:
            case Menu::none:     return -1;
        }
        return -1;
    }

    void show(Menu next) {
        menu = next;
        cursor = std::max(0, selection());
        syncControls();
        setWantsKeyboardFocus(next != Menu::none);
        setMouseCursor(next == Menu::none ? juce::MouseCursor::UpDownResizeCursor
                                          : juce::MouseCursor::PointingHandCursor);
        if (next != Menu::none && isShowing()) grabKeyboardFocus();
        repaint();
    }

    // Keep the host's .mudpreset format, path and programme notifications.
    // The processor type is complete when MUD instantiates the callbacks.
    template<class Engine = Processor>
    void presetFile(bool save) {
        using File = juce::File;
        using Browser = juce::FileBrowserComponent;
        auto folder = File::getSpecialLocation(File::userApplicationDataDirectory)
            .getChildFile("MUD").getChildFile("Presets").getChildFile(processor->getName());
        if (save) folder.createDirectory();
        chooser = std::make_unique<juce::FileChooser>(save ? "Save preset" : "Open preset", folder, "*.mudpreset");
        const int flags = save ? (Browser::saveMode | Browser::warnAboutOverwriting) : Browser::openMode;
        chooser->launchAsync(Browser::canSelectFiles | flags,
            [safe = juce::Component::SafePointer<CanvasProgram>(this), save](const juce::FileChooser& dialog) {
                if (!safe || dialog.getResult() == File{}) return;
                auto& engine = *static_cast<Engine*>(safe->processor);
                auto file = dialog.getResult().withFileExtension("mudpreset");
                juce::MemoryBlock snapshot;
                if (save) engine.getStateInformation(snapshot);
                if (save ? Engine::savePreset(file, snapshot) : engine.openPreset(file)) {
                    engine.userPreset(file.getFileNameWithoutExtension());
                    engine.updateHostDisplay(juce::AudioProcessor::ChangeDetails{}.withNonParameterStateChanged(true));
                } else {
                    juce::AlertWindow::showMessageBoxAsync(
                        juce::MessageBoxIconType::WarningIcon,
                        "Preset error",
                        String(save ? "Could not save " : "Could not open ") + file.getFileName());
                }
            });
    }

    void select(int index) {
        const auto which = menu;
        show(Menu::none);
        switch (which) {
            case Menu::presets:
                if (index >= processor->getNumPrograms()) return presetFile(index > processor->getNumPrograms());
                processor->setCurrentProgram(index);
                processor->updateHostDisplay(juce::AudioProcessor::ChangeDetails{}.withProgramChanged(true));
                break;
            case Menu::ranges: set(range, index); break;
            case Menu::modes:  set(mode, index); break;
            case Menu::keys:
            case Menu::scales: {
                const int parameter = (which == Menu::keys) ? root : scale;
                if (values[parameter] != index && values[edited]) set(edited, 0);
                set(parameter, index);
                break;
            }
            case Menu::settings:
            case Menu::none: break;
        }
    }

    juce::Point<float> toDesign(juce::Point<float> p) const {
        return {
            p.x * designWidth / float(std::max(1, getWidth())),
            p.y * designHeight / float(std::max(1, getHeight()))
        };
    }

    juce::AffineTransform designToWindow() const {
        return juce::AffineTransform::scale(
            float(getWidth()) / designWidth,
            float(getHeight()) / designHeight);
    }

    void trackAt(float x) {
        drag(tracking, juce::roundToInt(std::clamp((1150.f - x) / 249.f, 0.f, 1.f) * 100.f));
    }

    void stepRetune(int deltaMs) {
        set(glide, std::clamp(juce::roundToInt(get(glide)) + deltaMs, 0, 180));
    }

    // Input handling.
    bool hitTest(int x, int y) override {
        const auto p = toDesign({float(x), float(y)});
        if (menu == Menu::none) return Layout::retuneDial.contains(p);
        if (menu == Menu::settings) {
            return !Layout::trackingValue.contains(p) && !Layout::referenceValue.contains(p);
        }
        return true;
    }

    void mouseMove(const juce::MouseEvent& e) override {
        if (e.eventComponent != this || menu == Menu::none) return;
        const int row = popup().at(toDesign(e.position));
        if (row >= 0 && row != cursor) {
            cursor = row;
            repaint();
        }
    }

    void mouseDown(const juce::MouseEvent& e) override {
        if (e.eventComponent != this) return;
        const auto p = toDesign(e.position);

        if (menu == Menu::none) {
            if (e.mods.isPopupMenu() || e.mods.isAltDown() || e.getNumberOfClicks() >= 2) {
                if (auto* dial = glideControl.getComponent()) dial->mouseDown(e);
            } else if (e.mods.isLeftButtonDown()) {
                dragging = Drag::retune;
                retuneTurn = turnFor(get(glide));
                lastDragPos = p;
                moved = false;
            }
            return;
        }

        if (menu == Menu::settings && e.mods.isLeftButtonDown()) {
            if (Layout::trackingSlider.contains(p)) {
                dragging = Drag::tracking;
                trackAt(p.x);
            } else if (Layout::refDecrement.contains(p)) {
                set(reference, std::max(415, juce::roundToInt(get(reference)) - 1));
            } else if (Layout::refIncrement.contains(p)) {
                set(reference, std::min(466, juce::roundToInt(get(reference)) + 1));
            }
        }

        const auto box = popup();
        const int row = box.at(p);
        if (row >= 0) select(row);
        else if (!box.bounds().contains(p)) show(Menu::none);
    }

    void mouseDrag(const juce::MouseEvent& e) override {
        if (e.eventComponent != this || dragging == Drag::none) return;
        const auto p = toDesign(e.position);
        if (dragging == Drag::tracking) {
            trackAt(p.x);
            return;
        }
        const auto delta = p - lastDragPos;
        if (!moved) {
            if (delta.getDistanceFromOrigin() < 2.5f) return;
            vertical = std::abs(delta.y) >= std::abs(delta.x);
            moved = true;
        }
        lastDragPos = p;
        const double distance = vertical ? -delta.y : delta.x;
        const double scale = e.mods.isShiftDown() ? .14 : 1.;
        retuneTurn = std::clamp(retuneTurn + distance * scale / 220., 0., 1.);
        drag(glide, msFor(retuneTurn));
    }

    void mouseUp(const juce::MouseEvent& e) override {
        auto* knob = e.eventComponent;
        if (knob == this) {
            const auto gesture = std::exchange(dragging, Drag::none);
            if (gesture == Drag::none) return;
            finishDrag();
            if (gesture != Drag::retune || moved) return;
            knob = glideControl.getComponent();
            if (!knob) return;
        }
        if (!e.mouseWasClicked() || e.getNumberOfClicks() != 1
            || e.mods.isPopupMenu() || e.mods.isAltDown()) {
            return;
        }
        const auto id = knob->getComponentID();
        const auto p = toDesign(e.getEventRelativeTo(this).position);
        if ((id == "glide" && p.y < 329.f)
            || (id == "humanize" && p.y < 198.f)
            || (id == "freedom" && p.y < 345.f)
            || (id == "transition" && p.x < 114.f)
            || (id == "tolerance" && p.x < 310.f)) {
            return;
        }
        knob->keyPressed(juce::KeyPress(juce::KeyPress::returnKey));
    }

    void mouseWheelMove(const juce::MouseEvent& e, const juce::MouseWheelDetails& wheel) override {
        if (e.eventComponent == this && menu == Menu::none && wheel.deltaY != 0.f)
            stepRetune(wheel.deltaY > 0.f ? -1 : 1);
    }

    bool keyPressed(const juce::KeyPress& k, juce::Component* source) override {
        using Key = juce::KeyPress;
        if (source != glideControl.getComponent()) return false;
        const int code = k.getKeyCode();
        if (code == Key::leftKey || code == Key::downKey) stepRetune(1);
        else if (code == Key::rightKey || code == Key::upKey) stepRetune(-1);
        else if (code == Key::pageUpKey) stepRetune(-10);
        else if (code == Key::pageDownKey) stepRetune(10);
        else if (code == Key::homeKey) set(glide, 180);
        else if (code == Key::endKey) set(glide, 0);
        else return false;
        return true;
    }

    bool keyPressed(const juce::KeyPress& k) override {
        using Key = juce::KeyPress;
        if (menu == Menu::none) return false;
        if (k == Key::escapeKey) {
            show(Menu::none);
            return true;
        }
        if (menu == Menu::settings) return false;

        const auto box = popup();
        if (k == Key::returnKey || k == Key::spaceKey) {
            select(cursor);
            return true;
        }
        if (k == Key::leftKey || k == Key::upKey) {
            cursor = std::max(0, cursor - (k == Key::upKey ? box.columns : 1));
        } else if (k == Key::rightKey || k == Key::downKey) {
            cursor = std::min(box.count - 1, cursor + (k == Key::downKey ? box.columns : 1));
        } else {
            return false;
        }
        repaint();
        return true;
    }

    // Drawing helpers.
    static void drawTextWithFont(Graphics& g, const String& s, float x, float y, float width,
                                 float height, Colour colour, const juce::Font& f, bool left) {
        g.setColour(colour);
        g.setFont(f);
        g.drawText(s, Box(x, y - height * .6f, width, height * 1.2f),
                   left ? juce::Justification::centredLeft : juce::Justification::centred, false);
    }

    void drawText(Graphics& g, const String& s, float x, float y, float width, float height,
                  Colour colour, bool bold = true, bool left = false, bool mono = false) const {
        drawTextWithFont(g, s, x, y, width, height, colour, fonts.get(height, bold, mono), left);
    }

    // Measure the pair as a single label so the smaller unit stays attached
    // when automation crosses a sign or adds a digit.
    void drawNumber(Graphics& g, Parameter id, const char* unit, float x, float y,
                    float size, float anchor = 0.f) const {
        const int v = values[id];
        String digits;
        if (id == transpose || id == formant) {
            digits = String(v * .1, 1).replaceCharacter('-', 0x2212);
            if (v > 0) digits = "+" + digits;
        } else {
            digits = String(v);
        }
        const String unitStr(unit);
        const float small = size * .67f;
        const auto digitFont = fonts.get(size, true);
        const auto unitFont = fonts.get(small, false);
        const float digitsWidth = juce::GlyphArrangement::getStringWidth(digitFont, digits);
        const float unitWidth = juce::GlyphArrangement::getStringWidth(unitFont, unitStr);
        const float gap = (unit[0] == '%' && unit[1] == '\0') ? 2.f : 5.f;
        x -= anchor * (digitsWidth + gap + unitWidth);
        drawTextWithFont(g, digits, x, y, digitsWidth + 2.f, size, Palette::white, digitFont, true);
        drawTextWithFont(g, unitStr, x + digitsWidth + gap, y + size * .10f,
                         unitWidth + 2.f, small, Palette::sub, unitFont, true);
    }

    void drawVoice(Graphics& g, Parameter id, float x, float maxRange) const {
        const bool bipolar = (id != vibrato);
        g.setColour(Palette::voiceWell);
        g.fillRoundedRectangle(x, 496.f, 108.f, 46.f, 6.f);
        drawNumber(g, id, bipolar ? "st" : "%", x + 54.f, 518.f, 24.f, .5f);

        const float zero = bipolar ? (x + 54.f) : x;
        const float end = zero + (bipolar ? 54.f : 108.f) * float(values[id]) / maxRange;
        g.setColour(Palette::accent.withAlpha(.48f));
        g.fillRect(std::min(zero, end), 540.f, std::abs(end - zero), 2.f);
        g.setColour(Palette::accent);
        g.fillRect(std::clamp(end - 3.f, x, x + 102.f), 540.f, 6.f, 2.f);
    }

    void drawHeaderValues(Graphics& g) const {
        drawText(g, rangeNames[std::clamp(values[range], 0, 3)], 542.f, 48.f, 177.f, 23.f,
                 Palette::white, true, true);
        g.setColour(menu == Menu::settings ? Palette::accent : Palette::gearIdle);
        g.strokePath(gearPath, juce::PathStrokeType(1.8f, juce::PathStrokeType::curved));
    }

    void drawControlValues(Graphics& g) const {
        drawNumber(g, glide, "ms", 122.5f, 348.f, 38.f, .5f);
        drawNumber(g, humanize, "%", 314.f, 211.f, 22.f, .5f);
        drawNumber(g, freedom, "%", 314.f, 358.f, 22.f, .5f);
        drawNumber(g, transition, "ms", 180.f, 415.f, 22.f, 1.f);
        drawNumber(g, tolerance, "ct", 379.f, 415.f, 22.f, 1.f);
        if (values[midi]) {
            g.setColour(Palette::midiVeil);
            g.fillRect(209.f, 389.f, 180.f, 52.f);
        }
        drawVoice(g, transpose, 21.f, 120.f);
        drawVoice(g, formant, 146.f, 40.f);
        drawVoice(g, vibrato, 271.f, 150.f);
    }

    void drawPitchReadout(Graphics& g) const {
        const int midiNote = juce::roundToInt(pitch);
        const int pc = midiNote % 12;
        const bool sharp = midiNote > 0 && isSharp(pc);
        const auto fg = values[power] ? Palette::white : Palette::sub;
        const float cx = (midiNote == 0) ? 792.f : sharp ? 771.f : 777.f;

        drawText(g, midiNote > 0 ? String(noteLetters[pc]) : String::charToString(0x2013),
                 cx - 78.f, 268.f, 156.f, sharp ? 154.f : 166.f, fg);
        if (sharp) drawText(g, String::charToString(0x266f), 808.f, 236.f, 52.f, 57.f, fg);
        if (midiNote > 0) {
            drawText(g, String(midiNote / 12 - 1),
                     sharp ? 808.f : 809.f, sharp ? 283.f : 231.f, 52.f, 49.f, fg);
        }

        int anyAllowed = 0;
        for (int row = 0; row < numOctaves; ++row) anyAllowed |= mask(row);

        String status;
        if (!values[power]) status = "Bypassed";
        else if (values[midi] && target == 0.) status = String::fromUTF8("MIDI \xe2\x80\x94");
        else if (anyAllowed == 0 && !values[midi]) status = "No targets";
        else if (midiNote == 0) status = "No pitch";

        const bool numeric = status.isEmpty();
        if (numeric) {
            if (cents <= -.05) status = String::charToString(0x2212);
            else if (cents >= .05) status = "+";
            status += String(std::abs(cents), 1) + " ct";
        }
        drawText(g, status, 682.f, 351.f, 220.f, numeric ? 32.f : 24.f,
                 values[power] ? Palette::accent : Palette::sub, true, false, numeric);
    }

    void drawRulerLabels(Graphics& g) const {
        const auto rulerFont = fonts.get(17.f, false, true);
        for (int i = -5; i <= 5; ++i) {
            drawTextWithFont(g, rulerLabels[i + 5], 757.f + i * 68.6f, 544.f, 70.f, 17.f,
                             i != 0 ? Palette::sub : Palette::white, rulerFont, false);
        }
    }

    void drawKeyBar(Graphics& g) const {
        drawText(g, noteName(values[root]), 68.f, 594.f, 39.f, 21.f, Palette::white, true, true);
        if (values[midi]) {
            g.setColour(Palette::midiVeil);
            g.fillRect(16.f, 570.f, 555.f, 48.f);
            g.fillRect(1075.f, 570.f, 97.f, 48.f);
        }
    }

    void drawPianoKeys(Graphics& g) const {
        auto* parent = getParentComponent();
        if (!parent) return;

        // Use the host's rounded bounds, including at fractional zoom. The
        // canvas and the buttons are direct siblings in the editor.
        const auto origin = parent->getPosition().toFloat();
        const float sx = designWidth / float(std::max(1, getWidth()));
        const float sy = designHeight / float(std::max(1, getHeight()));

        const int targetNote = juce::roundToInt(target);
        const int pitchNote = juce::roundToInt(pitch);
        const bool powered = values[power] != 0;
        const bool midiMode = values[midi] != 0;
        const auto octaveFont = fonts.get(14.f, false);

        std::array<int, numOctaves> octaveMasks {};
        for (int row = 0; row < numOctaves; ++row) octaveMasks[row] = mask(row);

        juce::Path sharpPath;
        // Same stacking order as the native controls in view.blood.
        for (bool sharpPass : {false, true}) {
            for (int key = 0; key < numKeys; ++key) {
                const int pc = key % 12;
                if (isSharp(pc) != sharpPass) continue;
                auto* button = piano[key].getComponent();
                if (!button) continue;

                const auto b = button->getBounds().toFloat();
                const Box area((b.getX() - origin.x) * sx, (b.getY() - origin.y) * sy,
                               b.getWidth() * sx, b.getHeight() * sy);
                const Box face = sharpPass ? area : area.reduced(.75f, 0.f);

                const int note = firstNote + key;
                const bool playing = powered && targetNote == note;
                const bool heard = pitchNote == note;
                const bool allowed = !midiMode && ((octaveMasks[key / 12] & (1 << pc)) != 0);

                if (playing) {
                    g.setTiledImageFill(keyLight, 0, juce::roundToInt(face.getY()), 1.f);
                } else {
                    const Colour natural = allowed ? Palette::keyNaturalOn : Palette::keyNaturalOff;
                    const Colour accidental = allowed ? Palette::keySharpOn : Palette::keySharpOff;
                    g.setColour(sharpPass ? accidental : natural);
                }

                if (sharpPass) {
                    sharpPath.clear();
                    sharpPath.addRoundedRectangle(face.getX(), face.getY(), face.getWidth(), face.getHeight(),
                                                  2.5f, 2.5f, false, false, true, true);
                    g.fillPath(sharpPath);
                } else {
                    g.fillRoundedRectangle(face, 2.5f);
                }

                const float cx = face.getCentreX();
                const float bottom = face.getBottom();
                if (pc == 0) {
                    const auto fg = playing ? Palette::ink
                                  : allowed ? Palette::keyOctaveOn : Palette::keyOctaveOff;
                    drawTextWithFont(g, octaveLabels[key / 12], face.getX(), bottom - 15.f,
                                     face.getWidth(), 14.f, fg, octaveFont, false);
                }
                if (heard && !playing) {
                    // Keep the incoming pitch visible when it differs from the target.
                    g.setColour(Palette::white);
                    g.fillRoundedRectangle(cx - 4.f, bottom - 6.f, 8.f, 2.5f, 1.25f);
                } else if (!allowed && !playing && !midiMode) {
                    g.setColour(Palette::keyOffDash);
                    g.fillRoundedRectangle(cx - 2.5f, bottom - 6.f, 5.f, 1.5f, .75f);
                }
            }
        }
    }

    void drawMenu(Graphics& g) const {
        const auto box = popup();
        const int selected = selection();
        const auto panel = box.bounds();

        g.setColour(Palette::menuShadow);
        g.fillRoundedRectangle(panel.expanded(2.f).translated(0.f, 4.f), 9.f);
        g.setColour(Palette::menuBg);
        g.fillRoundedRectangle(panel, 6.f);

        for (int i = 0; i < box.count; ++i) {
            const auto item = box.item(i);
            const bool chosen = (selected == i);
            if (chosen || cursor == i) {
                g.setColour(chosen ? Palette::menuSelected : Palette::menuHover);
                g.fillRoundedRectangle(item.reduced(1.f), 4.f);
            }
            const bool fileItem = (menu == Menu::presets && i >= processor->getNumPrograms());
            const float x = item.getX() + 12.f;
            const float y = item.getCentreY();
            const float contentWidth = item.getWidth() - (menu == Menu::modes ? 96.f : 42.f);
            drawText(g, itemName(i), x, y, contentWidth, 19.f,
                     chosen ? Palette::accent : fileItem ? Palette::sub : Palette::white,
                     chosen, true);
            if (menu == Menu::modes) {
                drawText(g, modeLatencies[i], item.getRight() - 97.f, y, 66.f, 16.f,
                         chosen ? Palette::accent : Palette::sub, false, false, true);
            }
            if (chosen) {
                const float right = item.getRight() - 14.f;
                g.setColour(Palette::accent);
                g.drawLine(right - 11.f, y, right - 7.f, y + 4.f, 1.8f);
                g.drawLine(right - 7.f, y + 4.f, right, y - 4.f, 1.8f);
            }
        }

        if (menu == Menu::settings) {
            drawText(g, "Tracking", 900.f, 97.f, 140.f, 20.f, Palette::white, true, true);
            drawNumber(g, tracking, "%", 1150.f, 97.f, 22.f, 1.f);

            const float fillWidth = 249.f * (1.f - float(values[tracking]) * .01f);
            g.setColour(Palette::sliderTrack);
            g.fillRoundedRectangle(901.f, 127.f, 249.f, 4.f, 2.f);
            g.setColour(Palette::accent);
            g.fillRoundedRectangle(901.f, 127.f, fillWidth, 4.f, 2.f);
            g.fillEllipse(894.f + fillWidth, 122.f, 14.f, 14.f);

            drawText(g, "Noisy / Relaxed", 900.f, 154.f, 130.f, 16.f, Palette::sub, false, true);
            drawText(g, "Studio / Strict", 1057.f, 154.f, 100.f, 16.f, Palette::sub, false);
            drawText(g, "A4 reference", 900.f, 204.f, 117.f, 19.f, Palette::white, false, true);
            drawText(g, String::charToString(0x2212), 1014.f, 204.f, 30.f, 25.f, Palette::sub, false);
            drawNumber(g, reference, "Hz", 1086.f, 204.f, 22.f, .5f);
            drawText(g, "+", 1128.f, 204.f, 36.f, 25.f, Palette::sub, false);
        }
    }

    void paint(Graphics& g) override {
        if (getWidth() <= 0 || getHeight() <= 0) return;
        g.addTransform(designToWindow());

        if (g.clipRegionIntersects(Layout::pitchReadout.toNearestInt())) drawPitchReadout(g);
        if (g.clipRegionIntersects(Layout::rulerArea.toNearestInt()))    drawRulerLabels(g);
        if (g.clipRegionIntersects(Layout::headerArea.toNearestInt()))   drawHeaderValues(g);
        if (g.clipRegionIntersects(Layout::leftPanelArea.toNearestInt())) drawControlValues(g);
        if (g.clipRegionIntersects(Layout::keyBarArea.toNearestInt()))   drawKeyBar(g);
        if (g.clipRegionIntersects(Layout::keyboardArea.toNearestInt())) drawPianoKeys(g);
        if (menu != Menu::none) drawMenu(g);
    }

    template<class Canvas>
    void attachToCanvas(Canvas& c) {
        c.setInterceptsMouseClicks(false, true);
        c.addAndMakeVisible(*this);
        setMouseCursor(juce::MouseCursor::UpDownResizeCursor);
        processor = findParentComponentOfClass<juce::AudioProcessorEditor>()->getAudioProcessor();

        glideControl = control("glide");
        if (auto* dial = glideControl.getComponent()) dial->addKeyListener(this);

        get = [&c](int i) { return c.get(i); };
        set = [&c](int i, int v) { c.set(i, v); };
        // Keep one native automation gesture open across all pointer moves.
        drag = [&c](int i, int v) { c.down = 1; c.set(i, v); };
        finishDrag = [&c] { c.finish(); };

        constexpr const char* knobIds[9] = {
            "humanize", "freedom", "tracking", "reference", "transpose",
            "formant", "vibrato", "tolerance", "transition"
        };
        for (size_t i = 0; i < observedKnobs.size(); ++i) {
            observedKnobs[i] = control(knobIds[i]);
            if (auto* knob = observedKnobs[i].getComponent()) knob->addMouseListener(this, false);
        }
        for (int i = 0; i < numKeys; ++i) piano[i] = control("note" + String(i));
        syncControls();
    }

public:
    CanvasProgram() = default;

    ~CanvasProgram() override {
        if (auto* dial = glideControl.getComponent()) dial->removeKeyListener(this);
        for (auto& knob : observedKnobs)
            if (auto* comp = knob.getComponent()) comp->removeMouseListener(this);
    }

    template<class Canvas>
    void run(int handler, Canvas& c) {
        // Keep the note and meter together across short detection gaps.
        if (handler == tapPitch) {
            const int prevNote = juce::roundToInt(pitch);
            silence = c.signal > 0. ? 0. : (silence + c.dt);
            if (silence == 0. || silence > .31) pitch = std::max(0., c.signal);
            pitchChanged = (prevNote != juce::roundToInt(pitch));
            c.uniform(uniformPitch, pitch);
            return;
        }
        if (handler == tapTarget) {
            const int prevNote = juce::roundToInt(target);
            const bool prevZero = (target == 0.);
            if (silence == 0. || silence > .31) target = c.signal;
            pitchChanged |= (prevNote != juce::roundToInt(target)) || (prevZero != (target == 0.));
            c.uniform(uniformTarget, target);
            return;
        }
        if (handler == 0) return;

        const auto previous = values;
        for (int i = 0; i < int(values.size()); ++i) {
            const int precision = (i == transpose || i == formant) ? 10 : 1;
            values[i] = juce::roundToInt(c.get(i) * precision);
        }

        if (handler >= menuBase && handler < menuBase + 6) {
            const auto targetMenu = static_cast<Menu>(handler - menuBase);
            show(menu == targetMenu ? Menu::none : targetMenu);
            return;
        }
        if (handler >= noteBase && handler < noteBase + numKeys && !values[midi]) {
            editNote(c, handler - noteBase);
            return;
        }
        if (handler != tapCents) return;

        if (silence == 0. || silence > .31) cents = pitch > 0. ? c.signal : 0.;
        c.uniform(uniformCents, cents);

        const double turn = (dragging == Drag::retune) ? retuneTurn : turnFor(c.get(glide));
        c.uniform(uniformRetuneTurn, turn);
        fluids[0].advance(c, uniformFluidRetune, turn);
        fluids[1].advance(c, uniformFluidHumanize, c.normalized(humanize));
        fluids[2].advance(c, uniformFluidFreedom, c.normalized(freedom));

        if (!getParentComponent()) attachToCanvas(c);

        if (values[midi] != previous[midi]) {
            if (menu == Menu::keys || menu == Menu::scales) show(Menu::none);
            syncControls();
        }

        const auto canvasBounds = c.getLocalBounds();
        if (getBounds() != canvasBounds) setBounds(canvasBounds);

        const int nextDisplayedCents = pitch > 0. ? juce::roundToInt(cents * 10.) : 0;
        const bool centsTextChanged = (std::exchange(displayedCents, nextDisplayedCents) != nextDisplayedCents);
        if (values != previous) {
            repaint();
        } else if (pitchChanged || centsTextChanged) {
            const auto toWindow = designToWindow();
            repaint(Layout::pitchReadout.transformedBy(toWindow).getSmallestIntegerContainer());
            if (pitchChanged) {
                repaint(Layout::keyboardArea.transformedBy(toWindow).getSmallestIntegerContainer());
            }
        }
    }
};

} // namespace mud::host
