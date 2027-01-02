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

    // Indices follow the existing host parameter order in plugin.blood.
    enum Parameter { glide=1, root, scale, range, tracking, humanize, reference,
                     link, edited, firstMask, freedom=16, vibrato, transpose,
                     formant, midi, power, tolerance, transition, mode };
    enum class Menu { none, ranges, modes, presets, keys, scales, settings };
    Menu menu = Menu::none;
    std::array<int, mode+1> values {};
    double pitch = 0, target = 0, cents = 0, silence = 0;
    bool pitchChanged = false;
    int cursor = -1;
    std::function<double(int)> get;
    std::function<void(int, int)> set;
    std::function<void(int, int)> drag;
    std::function<void()> finishDrag;
    juce::AudioProcessor* processor = nullptr;
    std::unique_ptr<juce::FileChooser> chooser;
    enum class Drag { none, retune, tracking };
    Drag dragging = Drag::none;
    juce::Point<float> last;
    bool moved = false, vertical = true;
    double retuneTurn = 0;
    // Only the dial is logarithmic. Host values and presets stay in ms.
    // A 2 ms knee gives 0–10 ms just under 40% of the 270 degree sweep.
    static double turnFor(double ms) { return 1. - std::log1p(ms / 2.) / std::log(91.); }
    static int msFor(double turn) { return juce::roundToInt(2. * std::expm1((1.-turn) * std::log(91.))); }

    const Colour ink{0xff101114}, white{0xfff2f3f5}, accent{0xffb1c6ff}, sub{0xffaaaeb9};
    static constexpr const char* names[] = {"C","C#","D","D#","E","F","F#","G","G#","A","A#","B"};
    static constexpr const char* ranges[] = {"Auto","Bass / Baritone","Tenor / Alto","Soprano"};

    // Two coupled masses. The pointer goes directly to its target while
    // friction drags the outer film and a slower, heavier core along.
    struct Fluid {
        double film = 0, core = 0, filmSpeed = 0, coreSpeed = 0;
        bool ready = false;

        template<class Canvas>
        void advance(Canvas& c, int slot, double angle) {
            if (!ready) {
                film = core = angle;
                ready = true;
            }
            const auto elapsed = std::clamp(c.dt, 0., .1);
            const int steps = std::max(1, int(std::ceil(elapsed * 120)));
            const auto dt = elapsed / steps;
            for (int i = 0; i < steps; ++i) {
                const double torque = 93.*(film-core) + 6.*(filmSpeed-coreSpeed);
                filmSpeed += dt*(290.*(angle-film) - 23.*filmSpeed - .22*torque);
                coreSpeed += dt*(torque - 5.*coreSpeed);
                film += dt*filmSpeed;
                core += dt*coreSpeed;
            }
            c.uniform(slot, film);
            c.uniform(slot+1, core);
            c.uniform(slot+2, std::tanh(.18*coreSpeed + .8*(film-core)));
        }
    };
    std::array<Fluid,3> fluids;

    int signature() const { return 1 + values[root] + 12 * values[scale]; }

    int mask(int row) const {
        if (values[edited] == signature()) return values[firstMask + row];
        constexpr int scales[] = {4095, 2741, 1453, 661};
        const int rotated = scales[values[scale]] << values[root];
        return (rotated & 4095) | (rotated >> 12);
    }

    static constexpr int firstNote = 24; // C1
    static constexpr int numOctaves = 6;
    static constexpr int numKeys = 12*numOctaves;

    template<class Canvas>
    void editNote(Canvas& c, int index) {
        const int octave = index / 12;
        const int bit = 1 << (index % 12);
        // Linking never discards existing octave edits. A click sets just
        // this pitch class to the new state of the clicked key in each row.
        const bool clear = (mask(octave) & bit) != 0;
        for (int row = 0; row < numOctaves; ++row) {
            int bits = mask(row);
            if (values[link] || row == octave) bits = clear ? bits & ~bit : bits | bit;
            if (bits != values[firstMask+row]) c.set(firstMask+row, bits);
        }
        c.set(edited, signature());
    }

    juce::Component* control(const String& id) const {
        auto* canvas = getParentComponent();
        auto* editor = canvas ? canvas->getParentComponent() : nullptr;
        return editor ? editor->findChildWithID(id) : nullptr;
    }

    const Box keyboardArea{22,621,1140,94};
    using ButtonRef = juce::Component::SafePointer<juce::Component>;
    std::array<ButtonRef,numKeys> piano;

    void syncControls() {
        const bool open = menu == Menu::settings;
        for (auto id : {"tracking","reference"})
            if (auto* knob = control(id)) knob->setVisible(open);
        // MUD draws the values separately. Remove the transparent hit regions
        // too, since the host can dispatch a drag to a disabled component.
        for (auto id : {"root","scale","link","tolerance","reset"})
            if (auto* item = control(id)) item->setVisible(!values[midi]);
        for (auto& note : piano)
            if (note) note->setVisible(!values[midi]);
    }

    // All selectors use the same row geometry, hit testing and focus path.
    // Multi-column menus can stay clear of the pitch readout.
    struct Popup {
        float x, y, columnWidth;
        int columns, count;
        float customHeight = 0;
        static constexpr float row = 38, inset = 7;
        float height() const { return customHeight ? customHeight : 2*inset + row*((count+columns-1)/columns); }
        Box bounds() const { return {x,y,columnWidth*columns+2*inset,height()}; }
        Box item(int index) const {
            return {x+inset+columnWidth*(index%columns), y+inset+row*(index/columns), columnWidth,row};
        }
        int at(juce::Point<float> p) const {
            for (int i = 0; i < count; ++i)
                if (item(i).contains(p)) return i;
            return -1;
        }
    };

    Popup popup() const {
        Popup box {};
        switch (menu) {
            case Menu::presets: return {222,69,241,1,processor->getNumPrograms()+2};
            case Menu::ranges:  return {528,69,208,1,4};
            case Menu::modes:   return {778,69,220,1,3};
            case Menu::keys:    box = {16,0,78,3,12}; break;
            case Menu::scales:  box = {148,0,176,1,4}; break;
            case Menu::settings: return {879,69,279,1,0,164};
            case Menu::none: return {};
        }
        box.y = 566 - box.height();
        return box;
    }

    static String noteName(int i) { return String(names[i]).replaceCharacter('#',0x266f); }

    String itemName(int i) const {
        constexpr const char* modes[] = {"Live","Low Latency","Studio"};
        constexpr const char* scales[] = {"Chromatic","Major","Minor","Pentatonic"};
        switch (menu) {
            case Menu::presets:
                if (i < processor->getNumPrograms()) return processor->getProgramName(i);
                return i == processor->getNumPrograms() ? "Open preset..." : "Save preset as...";
            case Menu::ranges:  return ranges[i];
            case Menu::modes:   return modes[i];
            case Menu::keys:    return noteName(i);
            case Menu::scales:  return scales[i];
            case Menu::settings:
            case Menu::none:    return {};
        }
        return {};
    }

    template<class Engine = Processor>
    int selection() const {
        switch (menu) {
            case Menu::presets: {
                const int i = processor->getCurrentProgram();
                auto label = static_cast<Engine*>(processor)->presetLabel();
                return label == processor->getProgramName(i) || label == processor->getProgramName(i)+" *" ? i : -1;
            }
            case Menu::ranges:  return values[range];
            case Menu::modes:   return values[mode];
            case Menu::keys:    return values[root];
            case Menu::scales:  return values[scale];
            case Menu::settings:
            case Menu::none:    return -1;
        }
        return -1;
    }

    void show(Menu next) {
        menu = next;
        cursor = std::max(0,selection());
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
        chooser = std::make_unique<juce::FileChooser>(save ? "Save preset" : "Open preset",folder,"*.mudpreset");
        const int flags = save ? Browser::saveMode | Browser::warnAboutOverwriting : Browser::openMode;
        chooser->launchAsync(Browser::canSelectFiles | flags,
            [safe=juce::Component::SafePointer<CanvasProgram>(this),save](const juce::FileChooser& dialog) {
                if (!safe || dialog.getResult() == File{}) return;
                auto& engine = *static_cast<Engine*>(safe->processor);
                auto file = dialog.getResult().withFileExtension("mudpreset");
                juce::MemoryBlock snapshot;
                if (save) engine.getStateInformation(snapshot);
                if (save ? Engine::savePreset(file,snapshot) : engine.openPreset(file)) {
                    engine.userPreset(file.getFileNameWithoutExtension());
                    engine.updateHostDisplay(juce::AudioProcessor::ChangeDetails{}.withNonParameterStateChanged(true));
                } else {
                    juce::AlertWindow::showMessageBoxAsync(juce::MessageBoxIconType::WarningIcon,
                        "Preset error", String(save ? "Could not save " : "Could not open ")+file.getFileName());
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
            case Menu::ranges: set(range,index); break;
            case Menu::modes: set(mode,index); break;
            case Menu::keys:
            case Menu::scales: {
                const int parameter = which == Menu::keys ? root : scale;
                if (values[parameter] != index && values[edited]) set(edited,0);
                set(parameter,index);
                break;
            }
            case Menu::settings:
            case Menu::none: break;
        }
    }

    juce::Point<float> design(juce::Point<float> p) const {
        return {p.x*1184 / std::max(1,getWidth()), p.y*730 / std::max(1,getHeight())};
    }

    bool hitTest(int x, int y) override {
        auto p = design({float(x),float(y)});
        if (menu == Menu::none) return Box(12,117,221,255).contains(p);
        return !(menu == Menu::settings && (Box(1060,80,96,34).contains(p) || Box(1044,186,84,36).contains(p)));
    }

    void mouseMove(const juce::MouseEvent& e) override {
        if (e.eventComponent != this || menu == Menu::none) return;
        const int row = popup().at(design(e.position));
        if (row >= 0 && row != cursor) { cursor = row; repaint(); }
    }

    void trackAt(float x) {
        drag(tracking,juce::roundToInt(std::clamp((1150.f-x)/249.f,0.f,1.f)*100));
    }

    void mouseDown(const juce::MouseEvent& e) override {
        if (e.eventComponent != this) return;
        const auto p = design(e.position);
        if (menu == Menu::none) {
            if (e.mods.isPopupMenu() || e.mods.isAltDown() || e.getNumberOfClicks() >= 2) {
                if (auto* dial = control("glide")) dial->mouseDown(e);
            } else if (e.mods.isLeftButtonDown()) {
                dragging = Drag::retune;
                retuneTurn = turnFor(get(glide));
                last = p;
                moved = false;
            }
            return;
        }
        if (menu == Menu::settings && e.mods.isLeftButtonDown()) {
            if (Box(892,115,267,28).contains(p)) {
                dragging = Drag::tracking;
                trackAt(p.x);
            } else if (Box(1014,186,30,36).contains(p)) {
                set(reference,std::max(415,juce::roundToInt(get(reference))-1));
            } else if (Box(1128,186,36,36).contains(p)) {
                set(reference,std::min(466,juce::roundToInt(get(reference))+1));
            }
        }
        const auto box = popup();
        const int row = box.at(p);
        if (row >= 0) select(row);
        else if (!box.bounds().contains(p)) show(Menu::none);
    }

    void mouseDrag(const juce::MouseEvent& e) override {
        if (e.eventComponent != this || dragging == Drag::none) return;
        const auto p = design(e.position);
        if (dragging == Drag::tracking) return trackAt(p.x);
        const auto delta = p-last;
        if (!moved) {
            if (delta.getDistanceFromOrigin() < 2.5f) return;
            vertical = std::abs(delta.y) >= std::abs(delta.x);
            moved = true;
        }
        last = p;
        const double distance = vertical ? -delta.y : delta.x;
        retuneTurn = std::clamp(retuneTurn + distance*(e.mods.isShiftDown() ? .14 : 1.)/220.,0.,1.);
        drag(glide,msFor(retuneTurn));
    }

    void mouseUp(const juce::MouseEvent& e) override {
        auto* knob = e.eventComponent;
        if (knob == this) {
            const auto gesture = std::exchange(dragging,Drag::none);
            if (gesture == Drag::none) return;
            finishDrag();
            if (gesture != Drag::retune || moved) return;
            knob = control("glide");
            if (!knob) return;
        }
        if (!e.mouseWasClicked() || e.getNumberOfClicks() != 1 || e.mods.isPopupMenu() || e.mods.isAltDown()) return;
        const auto id = knob->getComponentID();
        const auto p = design(e.getEventRelativeTo(this).position);
        if ((id == "glide" && p.y < 329) || (id == "humanize" && p.y < 198) ||
            (id == "freedom" && p.y < 345) || (id == "transition" && p.x < 114) ||
            (id == "tolerance" && p.x < 310)) return;
        knob->keyPressed(juce::KeyPress(juce::KeyPress::returnKey));
    }

    void stepRetune(int ms) {
        set(glide,std::clamp(juce::roundToInt(get(glide))+ms,0,180));
    }

    void mouseWheelMove(const juce::MouseEvent& e, const juce::MouseWheelDetails& wheel) override {
        if (e.eventComponent == this && menu == Menu::none && wheel.deltaY != 0)
            stepRetune(wheel.deltaY > 0 ? -1 : 1);
    }

    bool keyPressed(const juce::KeyPress& k, juce::Component* source) override {
        using Key = juce::KeyPress;
        if (source != control("glide")) return false;
        const int code = k.getKeyCode();
        if (code == Key::leftKey || code == Key::downKey) stepRetune(1);
        else if (code == Key::rightKey || code == Key::upKey) stepRetune(-1);
        else if (code == Key::pageUpKey) stepRetune(-10);
        else if (code == Key::pageDownKey) stepRetune(10);
        else if (code == Key::homeKey) set(glide,180);
        else if (code == Key::endKey) set(glide,0);
        else return false;
        return true;
    }

    bool keyPressed(const juce::KeyPress& k) override {
        using Key = juce::KeyPress;
        if (menu == Menu::none) return false;
        const auto box = popup();
        if (k == Key::escapeKey) show(Menu::none);
        else if (menu == Menu::settings) return false;
        else if (k == Key::returnKey || k == Key::spaceKey) select(cursor);
        else if (k == Key::leftKey || k == Key::upKey) cursor = std::max(0,cursor-(k == Key::upKey ? box.columns : 1));
        else if (k == Key::rightKey || k == Key::downKey) {
            cursor = std::min(box.count-1,cursor+(k == Key::downKey ? box.columns : 1));
        }
        else return false;
        repaint();
        return true;
    }

    static juce::Font font(float height, bool bold, bool mono = false) {
        auto options = juce::FontOptions(height, bold ? juce::Font::bold : juce::Font::plain);
        if (mono) options = options.withName(juce::Font::getDefaultMonospacedFontName());
       #if JUCE_MAC
        else options = options.withName("Helvetica Neue");
       #endif
        return juce::Font(options.withKerningFactor(mono ? -.045f : bold ? -.02f : 0.f));
    }

    static void text(Graphics& g, const String& s, float x, float y, float width, float height,
                     Colour colour, bool bold = true, bool left = false, bool mono = false) {
        g.setColour(colour);
        g.setFont(font(height,bold,mono));
        g.drawText(s, Box(x, y-height*.6f, width, height*1.2f),
                   left ? juce::Justification::centredLeft : juce::Justification::centred, false);
    }

    // Measure the pair as a single label so the smaller unit stays attached
    // when automation crosses a sign or adds a digit.
    void number(Graphics& g, Parameter id, const String& unit, float x, float y,
                float size, float anchor = 0) const {
        const int v = values[id];
        String digits(v);
        if (id == transpose || id == formant) {
            digits = String(v*.1,1).replaceCharacter('-',0x2212);
            if (v > 0) digits = "+" + digits;
        }
        const float small = size*.67f;
        const float width = juce::GlyphArrangement::getStringWidth(font(size,true),digits);
        const float units = juce::GlyphArrangement::getStringWidth(font(small,false),unit);
        const float gap = unit == "%" ? 2.f : 5.f;
        x -= anchor * (width + gap + units);
        text(g,digits,x,y,width+2,size,white,true,true);
        text(g,unit,x+width+gap,y+size*.10f,units+2,small,sub,false,true);
    }

    void drawVoice(Graphics& g, Parameter id, float x, float range) const {
        const bool bipolar = id != vibrato;
        g.setColour(Colour(0xff101115));
        g.fillRoundedRectangle(x,496,108,46,6);
        number(g,id,bipolar ? "st" : "%",x+54,518,24,.5f);
        const float zero = bipolar ? x+54 : x;
        const float end = zero + (bipolar ? 54.f : 108.f)*values[id]/range;
        g.setColour(accent.withAlpha(.48f));
        g.fillRect(std::min(zero,end),540.f,std::abs(end-zero),2.f);
        g.setColour(accent);
        g.fillRect(std::clamp(end-3,x,x+102),540.f,6.f,2.f);
    }

    void drawValues(Graphics& g) const {
        text(g,ranges[values[range]],542,48,177,23,white,true,true);
        text(g,"Bypass",1094,37,74,19,values[power] ? sub : accent,true,true);
        juce::Path gear;
        for (int i = 0; i < 24; ++i) {
            const float angle = juce::MathConstants<float>::twoPi * (i-.5f)/24;
            const float r = i%4 < 2 ? 10.f : 8.f;
            const float x = 1013+r*std::sin(angle), y = 37-r*std::cos(angle);
            if (i == 0) gear.startNewSubPath(x,y);
            else gear.lineTo(x,y);
        }
        gear.closeSubPath();
        gear.addEllipse(1009.5f,33.5f,7,7);
        g.setColour(menu == Menu::settings ? accent : Colour(0xffd3d6df));
        g.strokePath(gear,juce::PathStrokeType(1.8f,juce::PathStrokeType::curved));
        number(g,glide,"ms",122.5f,348,38,.5f);
        number(g,humanize,"%",314,211,22,.5f);
        number(g,freedom,"%",314,358,22,.5f);
        number(g,transition,"ms",180,415,22,1);
        number(g,tolerance,"ct",379,415,22,1);
        if (values[midi]) {
            g.setColour(Colour(0x99141519));
            g.fillRect(209,389,180,52);
        }
        drawVoice(g,transpose,21,120);
        drawVoice(g,formant,146,40);
        drawVoice(g,vibrato,271,150);
    }

    void drawPitch(Graphics& g) const {
        const int m = juce::roundToInt(pitch);
        const bool sharp = m && names[m%12][1];
        const auto fg = values[power] ? white : sub;
        const float cx = !m ? 792 : sharp ? 771 : 777;
        text(g, m ? String(names[m%12]).substring(0,1) : String::charToString(0x2013),
             cx-78, 268, 156, sharp ? 154 : 166, fg);
        if (sharp) text(g,String::charToString(0x266f),808,236,52,57,fg);
        if (m) text(g,String(m/12-1),sharp ? 808 : 809,sharp ? 283 : 231,52,49,fg);
        int any = 0;
        for (int i = 0; i < numOctaves; ++i) any |= mask(i);
        String status;
        if (!values[power]) status = "Bypassed";
        else if (values[midi] && !target) status = "MIDI " + String::charToString(0x2014);
        else if (!any && !values[midi]) status = "No targets";
        else if (!m) status = "No pitch";
        const bool numeric = status.isEmpty();
        if (numeric) {
            if (cents <= -.05) status = String::charToString(0x2212);
            else if (cents >= .05) status = "+";
            status += String(std::abs(cents),1) + " ct";
        }
        text(g,status,682,351,220,numeric ? 32 : 24,values[power] ? accent : sub,true,false,numeric);
        for (int i = -5; i <= 5; ++i)
            text(g,(i>0 ? "+" : "")+String(i*20),757+i*68.6f,544,70,17,i ? sub : white,false,false,true);
    }

    // Print a short ordered-dither edge into the lit key. The tile is static
    // so a held note stays still, independent of level or repaint frequency.
    juce::Image makeKeyLight() const {
        constexpr int bayer[] = {0,8,2,10,12,4,14,6,3,11,1,9,15,7,13,5};
        juce::Image tile(juce::Image::RGB,4,96,false);
        for (int y = 0; y < tile.getHeight(); ++y)
            for (int x = 0; x < 4; ++x)
                tile.setPixelAt(x,y, y+3 > 2*bayer[4*(y%4)+x] ? accent : Colour(0xff42506a));
        return tile;
    }
    const juce::Image keyLight = makeKeyLight();

    void drawKey(Graphics& g, int key, bool sharp) const {
        auto* button = piano[key].getComponent();
        if (!button) return;
        // Use the host's rounded bounds, including at fractional zoom. The
        // canvas and the buttons are siblings in different coordinate spaces.
        const auto bounds = getLocalArea(button,button->getLocalBounds()).toFloat();
        const auto area = bounds.transformedBy(juce::AffineTransform::scale(1184.f/getWidth(),730.f/getHeight()));
        const auto face = sharp ? area : area.reduced(.75f,0.f);
        const int note = firstNote + key;
        const bool playing = values[power] && juce::roundToInt(target) == note;
        const bool heard = juce::roundToInt(pitch) == note;
        const bool allowed = !values[midi] && (mask(key/12) & (1 << (key%12))) != 0;
        if (playing) {
            g.setTiledImageFill(keyLight,0,juce::roundToInt(face.getY()),1.f);
        } else {
            const Colour natural(allowed ? 0xff454850 : 0xff292b31);
            const Colour accidental(allowed ? 0xff0b0c0f : 0xff17181c);
            g.setColour(sharp ? accidental : natural);
        }
        if (sharp) {
            juce::Path shape;
            shape.addRoundedRectangle(face.getX(),face.getY(),face.getWidth(),face.getHeight(),
                                      2.5f,2.5f,false,false,true,true);
            g.fillPath(shape);
        } else {
            g.fillRoundedRectangle(face,2.5f);
        }

        const float x = face.getCentreX();
        const float bottom = face.getBottom();
        if (key%12 == 0) {
            const auto fg = playing ? ink : allowed ? Colour(0xffd0d3db) : Colour(0xff9194a0);
            text(g,"C"+String(key/12+1),face.getX(),bottom-15,face.getWidth(),14,fg,false);
        }
        if (heard && !playing) {
            // Keep the incoming pitch visible when it differs from the target.
            g.setColour(white);
            g.fillRoundedRectangle(x-4,bottom-6,8,2.5f,1.25f);
        } else if (!allowed && !playing && !values[midi]) {
            g.setColour(Colour(0xff7b7f89));
            g.fillRoundedRectangle(x-2.5f,bottom-6,5,1.5f,.75f);
        }
    }

    void drawKeys(Graphics& g) const {
        text(g,noteName(values[root]),68,594,39,21,white,true,true);
        if (values[midi]) {
            g.setColour(Colour(0x99141519));
            g.fillRect(16,570,555,48);
            g.fillRect(1075,570,97,48);
        }
        if (!g.clipRegionIntersects(keyboardArea.toNearestInt())) return;
        // Same stacking order as the native controls in view.blood.
        for (bool sharp : {false,true})
            for (int i = 0; i < numKeys; ++i)
                if ((names[i%12][1] != 0) == sharp) drawKey(g,i,sharp);
    }

    void drawMenu(Graphics& g) const {
        const auto box = popup();
        const int selected = selection();
        const auto panel = box.bounds();
        g.setColour(Colour(0x57000000));
        g.fillRoundedRectangle(panel.expanded(2).translated(0,4),9);
        g.setColour(Colour(0xff202127));
        g.fillRoundedRectangle(panel,6);
        for (int i = 0; i < box.count; ++i) {
            const auto item = box.item(i);
            const bool chosen = selected == i;
            if (chosen || cursor == i) {
                g.setColour(Colour(chosen ? 0xff30394f : 0xff292b32));
                g.fillRoundedRectangle(item.reduced(1),4);
            }
            const bool file = menu == Menu::presets && i >= processor->getNumPrograms();
            const float x = item.getX()+12, y = item.getCentreY();
            const float content = item.getWidth() - (menu == Menu::modes ? 96 : 42);
            text(g,itemName(i),x,y,content,19,chosen ? accent : file ? sub : white,chosen,true);
            if (menu == Menu::modes) {
                constexpr const char* latency[] = {"0 ms","3.5 ms","50 ms"};
                text(g,latency[i],item.getRight()-97,y,66,16,chosen ? accent : sub,false,false,true);
            }
            if (chosen) {
                const float right = item.getRight()-14;
                g.setColour(accent);
                g.drawLine(right-11,y,right-7,y+4,1.8f);
                g.drawLine(right-7,y+4,right,y-4,1.8f);
            }
        }
        if (menu == Menu::settings) {
            text(g,"Tracking",900,97,140,20,white,true,true);
            number(g,tracking,"%",1150,97,22,1);
            const float width = 249.f*(1.f-values[tracking]*.01f);
            g.setColour(Colour(0xff444752));
            g.fillRoundedRectangle(901,127,249,4,2);
            g.setColour(accent);
            g.fillRoundedRectangle(901,127,width,4,2);
            g.fillEllipse(894+width,122,14,14);
            text(g,"Noisy / Relaxed",900,154,130,16,sub,false,true);
            text(g,"Studio / Strict",1057,154,100,16,sub,false);
            text(g,"A4 reference",900,204,117,19,white,false,true);
            text(g,String::charToString(0x2212),1014,204,30,25,sub,false);
            number(g,reference,"Hz",1086,204,22,.5f);
            text(g,"+",1128,204,36,25,sub,false);
        }
    }

    void paint(Graphics& g) override {
        g.addTransform(juce::AffineTransform::scale(getWidth()/1184.f,getHeight()/730.f));
        drawPitch(g);
        drawValues(g);
        drawKeys(g);
        if (menu != Menu::none) drawMenu(g);
    }

public:
    template<class Canvas>
    void run(int handler, Canvas& c) {
        // Keep the note and meter together across short detection gaps.
        if (handler == 1) {
            const auto previous = pitch;
            silence = c.signal > 0 ? 0 : silence + c.dt;
            if (silence == 0 || silence > .31) pitch = std::max(0.,c.signal);
            pitchChanged = juce::roundToInt(previous) != juce::roundToInt(pitch);
            c.uniform(0,pitch);
            return;
        }
        if (handler == 2) {
            const auto previous = target;
            if (silence == 0 || silence > .31) target = c.signal;
            pitchChanged |= previous != target;
            c.uniform(2,target);
            return;
        }
        if (handler == 0) return;

        const auto previous = values;
        for (int i = 0; i < int(values.size()); ++i) {
            const int precision = (i == transpose || i == formant) ? 10 : 1;
            values[i] = juce::roundToInt(c.get(i)*precision);
        }
        constexpr Menu menus[] = {Menu::ranges, Menu::settings, Menu::modes, Menu::presets, Menu::keys, Menu::scales};
        if (handler >= 10 && handler < 16) return show(menus[handler-10]);
        if (handler >= 20 && handler < 20+numKeys && !values[midi]) return editNote(c,handler-20);
        if (handler != 3) return;

        const auto previousCents = cents;
        if (silence == 0 || silence > .31) cents = pitch ? c.signal : 0.;
        c.uniform(1,cents);
        const double turn = dragging == Drag::retune ? retuneTurn : turnFor(c.get(glide));
        c.uniform(12,turn);
        fluids[0].advance(c,3,turn);
        fluids[1].advance(c,6,c.normalized(humanize));
        fluids[2].advance(c,9,c.normalized(freedom));
        if (!getParentComponent()) {
            c.setInterceptsMouseClicks(false,true);
            c.addAndMakeVisible(*this);
            setMouseCursor(juce::MouseCursor::UpDownResizeCursor);
            processor = findParentComponentOfClass<juce::AudioProcessorEditor>()->getAudioProcessor();
            if (auto* dial = control("glide")) dial->addKeyListener(this);
            get = [&c](int i){ return c.get(i); };
            set = [&c](int i,int v){ c.set(i,v); };
            // Keep one native automation gesture open across all pointer moves.
            drag = [&c](int i,int v){ c.down = 1; c.set(i,v); };
            finishDrag = [&c]{ c.finish(); };
            for (auto id : {"humanize","freedom","tracking","reference","transpose",
                            "formant","vibrato","tolerance","transition"})
                if (auto* knob = control(id)) knob->addMouseListener(this,false);
            for (int i = 0; i < numKeys; ++i) piano[i] = control("note"+String(i));
            syncControls();
        }
        if (values[midi] != previous[midi]) {
            if (menu == Menu::keys || menu == Menu::scales) show(Menu::none);
            syncControls();
        }
        setBounds(c.getLocalBounds());
        if (values != previous) repaint();
        else if (pitchChanged || previousCents != cents) {
            const auto scaleToWindow = juce::AffineTransform::scale(getWidth()/1184.f,getHeight()/730.f);
            repaint(Box(664,174,256,208).transformedBy(scaleToWindow).getSmallestIntegerContainer());
            if (pitchChanged) repaint(keyboardArea.transformedBy(scaleToWindow).getSmallestIntegerContainer());
        }
    }
};
} // namespace mud::host
