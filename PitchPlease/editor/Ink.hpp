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
    enum class Menu { none, ranges, octaves, modes, presets, keys, scales };
    Menu menu = Menu::none;
    std::array<int, mode+1> values {};
    double pitch = 0, target = 0, cents = 0, silence = 0;
    bool pitchChanged = false;
    int octave = 0, cursor = -1;
    std::function<void(int, int)> set;
    juce::AudioProcessor* processor = nullptr;
    std::unique_ptr<juce::FileChooser> chooser;
    bool draggingRetune = false;
    const Colour ink{0xff101114}, white{0xfff2f3f5}, accent{0xffabbfff}, sub{0xffaaaeb9};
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
    std::array<Fluid,4> fluids;

    int signature() const { return 1 + values[root] + 12 * values[scale]; }

    int mask(int row) const {
        if (values[edited] == signature()) return values[firstMask + row];
        constexpr int scales[] = {4095, 2741, 1453, 661};
        const int rotated = scales[values[scale]] << values[root];
        return (rotated & 4095) | (rotated >> 12);
    }

    int enabledRows(int key) const {
        int count = 0;
        for (int row = 0; row < 6; ++row)
            if ((!octave || row+1 == octave) && (mask(row) & (1 << key))) ++count;
        return count;
    }

    template<class Canvas>
    void editNote(Canvas& c, int key) {
        const int bit = 1 << key;
        const bool clear = enabledRows(key) == (octave ? 1 : 6);
        // Materialise all six masks before publishing a new signature.
        for (int row = 0; row < 6; ++row) {
            int bits = mask(row);
            if (!octave || row+1 == octave) bits = clear ? bits & ~bit : bits | bit;
            if (bits != values[firstMask+row]) c.set(firstMask+row, bits);
        }
        c.set(edited, signature());
    }

    juce::Component* control(const String& id) const {
        auto* canvas = getParentComponent();
        auto* editor = canvas ? canvas->getParentComponent() : nullptr;
        return editor ? editor->findChildWithID(id) : nullptr;
    }

    void syncControls() {
        const bool open = menu == Menu::ranges;
        for (auto id : {"tracking","reference"})
            if (auto* knob = control(id)) knob->setVisible(open);
        // MUD draws the values separately. Remove the transparent hit regions
        // too, since the host can dispatch a drag to a disabled component.
        for (auto id : {"root","scale","link","tolerance","reset"})
            if (auto* item = control(id)) item->setVisible(!values[midi]);
        for (int i = 0; i < 12; ++i)
            if (auto* note = control("note"+String(i))) note->setVisible(!values[midi]);
    }

    // All selectors use the same row geometry, hit testing and focus path.
    // Multi-column menus can stay clear of the pitch readout.
    struct Popup {
        float x, y, columnWidth;
        int columns, count;
        float extension = 0;
        static constexpr float row = 38, inset = 7;
        float height() const { return 2*inset + row*((count+columns-1)/columns); }
        Box bounds() const { return {x,y,columnWidth*columns+2*inset+extension,height()}; }
        bool fullFirstRow() const { return columns == 2 && count%2 == 1; }
        Box item(int index) const {
            if (fullFirstRow()) {
                if (index == 0) return {x+inset,y+inset,2*columnWidth,row};
                ++index;
            }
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
            case Menu::presets: return {311,83,241,1,processor->getNumPrograms()+2};
            case Menu::ranges:  return {506,83,175,2,4,298};
            case Menu::modes:   return {860,83,220,1,3};
            case Menu::keys:    box = {313,0,78,3,12}; break;
            case Menu::scales:  box = {482,0,176,1,4}; break;
            case Menu::octaves: box = {662,0,122,2,7}; break;
            case Menu::none: return {};
        }
        box.y = 548 - box.height();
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
            case Menu::octaves: return i ? octaveName(i) : "All octaves";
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
            case Menu::octaves: return octave;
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
            case Menu::octaves:
                octave = index;
                set(link,octave == 0 ? 1 : 0);
                break;
            case Menu::none: break;
        }
    }

    juce::Point<float> design(juce::Point<float> p) const {
        return {p.x*1184 / std::max(1,getWidth()), p.y*694 / std::max(1,getHeight())};
    }

    bool hitTest(int x, int y) override {
        auto p = design({float(x),float(y)});
        if (menu == Menu::none) return Box(36,119,220,179).contains(p);
        return !(menu == Menu::ranges && (Box(878,92,139,72).contains(p) || Box(1022,92,140,72).contains(p)));
    }

    void mouseMove(const juce::MouseEvent& e) override {
        if (e.eventComponent != this || menu == Menu::none) return;
        const int row = popup().at(design(e.position));
        if (row >= 0 && row != cursor) { cursor = row; repaint(); }
    }

    // Only reverse the gesture in the editor. The native control still
    // handles host automation, fine drag, numerical input and double-click.
    static juce::MouseEvent reversed(const juce::MouseEvent& e) {
        return e.withNewPosition(juce::Point<float>{e.position.x,e.position.x-e.position.y});
    }

    void mouseDown(const juce::MouseEvent& e) override {
        if (e.eventComponent != this) return;
        if (menu == Menu::none) {
            draggingRetune = true;
            if (auto* dial = control("glide")) dial->mouseDown(reversed(e));
            return;
        }
        const auto p = design(e.position);
        const auto box = popup();
        const int row = box.at(p);
        if (row >= 0) select(row);
        else if (!box.bounds().contains(p)) show(Menu::none);
    }

    void mouseDrag(const juce::MouseEvent& e) override {
        if (e.eventComponent == this && draggingRetune)
            if (auto* dial = control("glide")) dial->mouseDrag(reversed(e));
    }

    void mouseUp(const juce::MouseEvent& e) override {
        auto* knob = e.eventComponent;
        if (knob == this) {
            if (!std::exchange(draggingRetune,false)) return;
            knob = control("glide");
            if (!knob) return;
            knob->mouseUp(reversed(e));
        }
        if (!e.mouseWasClicked() || e.getNumberOfClicks() != 1 || e.mods.isPopupMenu() || e.mods.isAltDown()) return;
        const auto id = knob->getComponentID();
        const auto y = design(e.getEventRelativeTo(this).position).y;
        if ((id == "glide" && y < 258) || ((id == "humanize" || id == "freedom") && y < 422) ||
            (id == "vibrato" && y < 657) || ((id == "tracking" || id == "reference") && y < 125) ||
            (id == "transpose" && y < 585) || (id == "formant" && y < 651) ||
            ((id == "tolerance" || id == "transition") && y < 496)) return;
        knob->keyPressed(juce::KeyPress(juce::KeyPress::returnKey));
    }

    void mouseWheelMove(const juce::MouseEvent& e, const juce::MouseWheelDetails& wheel) override {
        if (e.eventComponent == this && menu == Menu::none && wheel.deltaY != 0)
            set(glide,std::clamp(values[glide]+(wheel.deltaY > 0 ? -1 : 1),0,180));
    }

    bool keyPressed(const juce::KeyPress& k, juce::Component* source) override {
        using Key = juce::KeyPress;
        if (source != control("glide")) return false;
        for (auto pair : {std::pair{Key::leftKey,Key::rightKey},std::pair{Key::upKey,Key::downKey},
                          std::pair{Key::homeKey,Key::endKey},std::pair{Key::pageUpKey,Key::pageDownKey}}) {
            if (k == pair.first || k == pair.second)
                return source->keyPressed(Key(k == pair.first ? pair.second : pair.first,k.getModifiers(),0));
        }
        return false;
    }

    bool keyPressed(const juce::KeyPress& k) override {
        using Key = juce::KeyPress;
        if (menu == Menu::none) return false;
        const auto box = popup();
        if (k == Key::escapeKey) show(Menu::none);
        else if (k == Key::returnKey || k == Key::spaceKey) select(cursor);
        else if (k == Key::leftKey || k == Key::upKey) cursor = std::max(0,cursor-(k == Key::upKey ? box.columns : 1));
        else if (k == Key::rightKey || k == Key::downKey) {
            const bool skipRow = k == Key::downKey && !(box.fullFirstRow() && cursor == 0);
            cursor = std::min(box.count-1,cursor+(skipRow ? box.columns : 1));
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

    void drawValues(Graphics& g) const {
        text(g,ranges[values[range]],610,51,177,23,white,true,true);
        number(g,glide,"ms",146,276,33,.5f);
        number(g,humanize,"%",81,436,24,.5f);
        number(g,freedom,"%",211,436,24,.5f);
        number(g,tolerance,"ct",81,511,23,.5f);
        number(g,transition,"ms",211,511,23,.5f);
        if (values[midi]) {
            g.setColour(Colour(0x9917181c));
            g.fillRect(17,467,126,70);
        }
        number(g,transpose,"st",81,599,23,.5f);
        number(g,formant,"st",81,665,23,.5f);
        number(g,vibrato,"%",211,670,23,.5f);
    }

    void drawPitch(Graphics& g) const {
        const int m = juce::roundToInt(pitch);
        const bool sharp = m && names[m%12][1];
        const auto fg = values[power] ? white : sub;
        const float cx = !m ? 738 : sharp ? 717 : 728;
        text(g, m ? String(names[m%12]).substring(0,1) : String::charToString(0x2013),
             cx-78, 258, 156, sharp ? 154 : 166, fg);
        if (sharp) text(g,String::charToString(0x266f),754,226,52,57,fg);
        if (m) text(g,String(m/12-1),sharp ? 754 : 767,sharp ? 273 : 225,52,49,fg);
        int any = 0;
        for (int i = 0; i < 6; ++i) any |= mask(i);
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
        text(g,status,628,337,220,numeric ? 32 : 24,values[power] ? accent : sub,true,false,numeric);
        for (int i = -5; i <= 5; ++i)
            text(g,(i>0 ? "+" : "")+String(i*20),703+i*77.2f,518,70,17,i ? sub : white,false,false,true);
    }

    static String octaveName(int n) {
        return n ? "C"+String(n)+String::charToString(0x2013)+"B"+String(n) : "All";
    }

    void drawKeys(Graphics& g) const {
        text(g,noteName(values[root]),321,595,95,22,white,true,true);
        text(g,octaveName(octave),716,595,133,22,white,true,true);
        const int activeNote = juce::roundToInt(target);
        for (int i = 0; i < 12; ++i) {
            const int count = enabledRows(i);
            const bool mixed = !octave && count && count < 6;
            const bool playing = values[power] && !values[midi] && activeNote && activeNote%12 == i &&
                                 (!octave || activeNote/12-1 == octave);
            const float x = 321.f+70*i;
            g.setColour(playing ? accent : Colour(count && !mixed ? 0xff303749 : 0xff1c1e24));
            g.fillRoundedRectangle(x,624,65,50,3);
            if (mixed && !playing) {
                g.setColour(Colour(0xff303749));
                g.fillRoundedRectangle(x,624,65,25,3);
            }
            if (count) {
                g.setColour(accent);
                g.fillRect(x+1,624.f,mixed ? 31.5f : 63.f,2.6f);
            }
            auto name = noteName(i);
            if (octave) name += String(octave);
            text(g,name,x,650,65,21,playing ? ink : count ? white : Colour(0xff858996));
        }
        if (values[midi]) {
            g.setColour(Colour(0xa30e0f12));
            g.fillRect(298,550,606,63);
            g.fillRect(1122,550,58,63);
            g.fillRect(315,622,849,56);
        }
    }

    void drawMenu(Graphics& g) const {
        const auto box = popup();
        const int selected = selection();
        const auto panel = box.bounds();
        g.setColour(Colour(0x57000000));
        g.fillRoundedRectangle(panel.expanded(2).translated(0,4),9);
        g.setColour(Colour(0xff3a3c45));
        g.fillRoundedRectangle(panel.expanded(1),7);
        g.setColour(Colour(0xff1c1d22));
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
            if (file && i == processor->getNumPrograms()) {
                g.setColour(Colour(0xff3a3c45));
                g.fillRect(x,item.getY(),item.getWidth()-24,1.f);
            }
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
        if (menu == Menu::ranges) {
            g.setColour(Colour(0xff3a3c45));
            g.fillRect(872,103,1,50);
            text(g,"Pitch tracking",887,114,122,17,sub,false);
            text(g,"A4 reference",1031,114,122,17,sub,false);
            number(g,tracking,"%",948,142,23,.5f);
            number(g,reference,"Hz",1092,142,23,.5f);
        }
    }

    void paint(Graphics& g) override {
        g.addTransform(juce::AffineTransform::scale(getWidth()/1184.f,getHeight()/694.f));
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
        if (values[link] && !previous[link]) octave = 0;
        constexpr Menu menus[] = {Menu::ranges, Menu::octaves, Menu::modes, Menu::presets, Menu::keys, Menu::scales};
        if (handler >= 10 && handler < 16) return show(menus[handler-10]);
        if (handler >= 20 && handler < 32 && !values[midi]) return editNote(c,handler-20);
        if (handler != 3) return;

        const auto previousCents = cents;
        if (silence == 0 || silence > .31) cents = pitch ? c.signal : 0.;
        c.uniform(1,cents);
        fluids[0].advance(c,3,1.-c.normalized(glide));
        fluids[1].advance(c,6,c.normalized(humanize));
        fluids[2].advance(c,9,c.normalized(freedom));
        fluids[3].advance(c,12,c.normalized(vibrato));
        if (!getParentComponent()) {
            c.setInterceptsMouseClicks(false,true);
            c.addAndMakeVisible(*this);
            setMouseCursor(juce::MouseCursor::UpDownResizeCursor);
            processor = findParentComponentOfClass<juce::AudioProcessorEditor>()->getAudioProcessor();
            if (auto* dial = control("glide")) dial->addKeyListener(this);
            set = [&c](int i,int v){ c.set(i,v); };
            for (auto id : {"humanize","freedom","tracking","reference","transpose",
                            "formant","vibrato","tolerance","transition"})
                if (auto* knob = control(id)) knob->addMouseListener(this,false);
            syncControls();
        }
        if (values[midi] != previous[midi]) {
            if (menu == Menu::octaves || menu == Menu::keys || menu == Menu::scales) show(Menu::none);
            syncControls();
        }
        setBounds(c.getLocalBounds());
        if (values != previous) repaint();
        else if (pitchChanged || previousCents != cents) {
            const auto scaleToWindow = juce::AffineTransform::scale(getWidth()/1184.f,getHeight()/694.f);
            repaint(Box(610,174,256,198).transformedBy(scaleToWindow).getSmallestIntegerContainer());
            if (pitchChanged) repaint(Box(315,622,849,56).transformedBy(scaleToWindow).getSmallestIntegerContainer());
        }
    }
};
} // namespace mud::host
