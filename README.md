# MacDown Classic

MacDown Classic is an open source Markdown editor for macOS, released under the MIT License. It is a fork of [MacDown](https://github.com/MacDownApp/macdown) by Tzu-ping Chung, who was inspired by [Chen Luo](https://twitter.com/chenluois)’s [Mou](http://mouapp.com). It keeps the original app building and running on current versions of macOS.

MacDown Classic can be installed next to MacDown. On first launch it copies your MacDown preferences and any styles or themes you added. It does not change the originals.

## Install

Download the zip file from the [releases page](https://github.com/jimjag/macdown-classic/releases), open it, and move MacDown Classic to your Applications folder.

The app is not notarized by Apple, so macOS blocks it the first time you open it. To allow it:

1. Try to open MacDown Classic, and close the warning.
2. Open System Settings and click **Privacy & Security**.
3. Scroll down, click **Open Anyway**, and then click **Open**.

You only need to do this once. Apple describes these steps in [Safely open apps on your Mac](https://support.apple.com/en-us/102445).

## Screenshot

![screenshot](assets/screenshot.png)

## License

MacDown Classic is released under the terms of MIT License. You may find the content of the license [here](http://opensource.org/licenses/MIT), or inside the `LICENSE` directory.

You may find full text of licenses about third-party components in the `LICENSE` directory, or the **About MacDown Classic** panel in the application.

The following editor themes and CSS files are extracted from [Mou](http://mouapp.com), courtesy of Chen Luo:

* Mou Fresh Air
* Mou Fresh Air+
* Mou Night
* Mou Night+
* Mou Paper
* Mou Paper+
* Tomorrow
* Tomorrow Blue
* Tomorrow+
* Writer
* Writer+
* Clearness
* Clearness Dark
* GitHub
* GitHub2

## Development

### Requirements

If you wish to build MacDown Classic yourself, you will need the following components/tools:

* Xcode (tested with 27.3)
* Git
* [Bundler](http://bundler.io)

> Note: Old versions of CocoaPods are not supported. Please use Bundler to execute CocoaPods, or make sure your CocoaPods is later than shown in `Gemfile.lock`.

> Note: The Command Line Tools (CLT) should be unnecessary. If you failed to compile without it, please install CLT with
>
>     xcode-select --install
>
> and report back.

MacDown Classic runs on macOS 12 or later, on both Apple Silicon and Intel.

### Environment Setup

After cloning the repository, run the following commands inside the repository root (directory containing this `README.md` file):

    git submodule update --init
    bundle config set --local path .bundle
    bundle install
    bundle exec pod install

and open `MacDown.xcworkspace` in Xcode. The first command initialises the dependency submodule(s) used in MacDown Classic; the others install CocoaPods into `.bundle` and use it to fetch the remaining dependencies.

Refer to the official guides of Git and CocoaPods if you need more instructions. If you run into build issues later on, try running the following commands to update dependencies:

    git submodule update
    bundle exec pod install

MacDown Classic depends a lot on other open source projects, such as [Hoedown](https://github.com/hoedown/hoedown) for Markdown-to-HTML rendering, [Prism](http://prismjs.com) for syntax highlighting (in code blocks), and [PEG Markdown Highlight](https://github.com/ali-rantakari/peg-markdown-highlight) for editor highlighting.
