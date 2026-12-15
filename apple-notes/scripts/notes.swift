// notes: a command-line tool for Apple Notes and nothing else. It lists the
// folder tree and the notes of a folder, and it creates, reads, edits, moves
// and deletes one note at a time.
//
// Apple Notes has no public framework, so the tool talks to it through Apple
// Events, using the fixed AppleScript below. Values from the command line are
// handed to its handlers as parameters; they are never pasted into the code.
//
// It cannot reach any other app, and it never creates, renames or deletes a
// folder. A note that already exists is named by its id; `edit` and `delete`
// also ask for its current title, so a mistyped id stops instead of destroying
// the neighbouring note.
//
// Exit codes: 0 done; 1 Notes refused or a check failed; 2 wrong usage or HTML
// in the wrong shape. The wrapper beside this file adds 3: could not compile.

import Foundation

// MARK: - The fixed AppleScript

let scriptSource = #"""
on listFolders(parentObject, indentation)
    set outputText to ""
    tell application "Notes"
        repeat with currentFolder in (folders of parentObject)
            set parentFolder to container of currentFolder
            if (id of parentFolder) is (id of parentObject) then
                set outputText to outputText & indentation & (name of currentFolder as text) & " (" & (count of notes of currentFolder) & ")" & linefeed
                set outputText to outputText & my listFolders(currentFolder, indentation & "  ")
            end if
        end repeat
    end tell
    return outputText
end listFolders

-- Accounts and folder names with note counts. No note titles, no content.
on listTree()
    set outputText to ""
    tell application "Notes"
        repeat with currentAccount in accounts
            set outputText to outputText & "Conta: " & (name of currentAccount as text) & linefeed
            set outputText to outputText & my listFolders(currentAccount, "  ")
        end repeat
    end tell
    return outputText
end listTree

-- The one account with exactly this name. `account "x"` would take the first
-- account that matches, whatever the case of the letters.
on findAccount(accountName)
    tell application "Notes"
        set matchCount to 0
        repeat with candidate in accounts
            considering case
                if (name of candidate as text) is accountName then
                    set selectedAccount to contents of candidate
                    set matchCount to matchCount + 1
                end if
            end considering
        end repeat
        if matchCount is not 1 then error "Conta não encontrada ou ambígua: " & accountName
        return selectedAccount
    end tell
end findAccount

-- Walks account > folder > subfolder by exact name. Stops when a level is
-- missing or when two folders share the name.
on findFolder(accountName, folderNames)
    set theFolder to my findAccount(accountName)
    tell application "Notes"
        repeat with folderName in folderNames
            set matchCount to 0
            repeat with candidate in (folders of theFolder)
                set candidateParent to container of candidate
                considering case
                    if (id of candidateParent is id of theFolder) and (name of candidate is (contents of folderName)) then
                        set selectedFolder to contents of candidate
                        set matchCount to matchCount + 1
                    end if
                end considering
            end repeat
            if matchCount is not 1 then error "Pasta não encontrada ou ambígua: " & (contents of folderName)
            set theFolder to selectedFolder
        end repeat
        return theFolder
    end tell
end findFolder

-- The id of a folder. Finding the folder is a call of its own, made before the
-- call that changes a note: an error here is an error with nothing changed.
on folderIDAt(accountName, folderNames)
    set theFolder to my findFolder(accountName, folderNames)
    tell application "Notes" to return (id of theFolder) as text
end folderIDAt

-- Where a folder is: the account and each folder down to it. The names are
-- joined by the unit separator (character 31), which no name can hold by
-- accident; a line break could sit inside a name and split it in two.
on folderTrail(theFolder)
    tell application "Notes"
        set trailText to ""
        set current to theFolder
        repeat 50 times
            if (class of current) is account then return (name of current as text) & trailText
            set trailText to (character id 31) & (name of current as text) & trailText
            set current to container of current
        end repeat
        error "não consegui subir da pasta até a conta"
    end tell
end folderTrail

-- Ids and titles of the notes that sit directly in one folder. No content.
-- The notes are fetched once, as references by id, so an id and a title on
-- the same line always belong to the same note.
on listNotes(accountName, folderNames)
    set theFolder to my findFolder(accountName, folderNames)
    set outputText to ""
    tell application "Notes"
        set noteList to (notes of theFolder)
        repeat with currentNote in noteList
            set outputText to outputText & ((id of currentNote) as text) & tab & (name of currentNote as text) & linefeed
        end repeat
    end tell
    return outputText
end listNotes

on createNote(theContent, destinationID)
    tell application "Notes"
        set theNote to make new note at folder id destinationID with properties {body:theContent}
        return (id of theNote) as text
    end tell
end createNote

on showNote(noteID)
    tell application "Notes"
        set theNote to note id noteID
        set theFolder to container of theNote
        return {(id of theFolder) as text, my folderTrail(theFolder), (name of theNote as text), (body of theNote as text)}
    end tell
end showNote

-- What has to be known before a note is changed. It leaves the body out: a
-- locked note has none to give.
on noteFacts(noteID)
    tell application "Notes"
        set theNote to note id noteID
        set theFolder to container of theNote
        return {(id of theFolder) as text, my folderTrail(theFolder), (name of theNote as text), ((password protected of theNote) as text), ((count of attachments of theNote) as text)}
    end tell
end noteFacts

-- The last look at a note, in the same call that changes it: it still has the
-- title and the folder the caller checked. Error 9001 means nothing changed.
on confirmUnchanged(theNote, expectedName, expectedFolderID)
    tell application "Notes"
        considering case
            if (name of theNote as text) is not expectedName then error "o título da nota mudou depois da conferência" number 9001
        end considering
        set currentFolder to container of theNote
        if ((id of currentFolder) as text) is not expectedFolderID then error "a nota mudou de pasta depois da conferência" number 9001
    end tell
end confirmUnchanged

on editNote(noteID, expectedName, expectedFolderID, expectedBody, theContent)
    tell application "Notes"
        set theNote to note id noteID
        my confirmUnchanged(theNote, expectedName, expectedFolderID)
        if (password protected of theNote) then error "a nota passou a ser protegida por senha" number 9001
        if (count of attachments of theNote) is not 0 then error "a nota passou a ter anexo" number 9001
        considering case
            if (body of theNote as text) is not expectedBody then error "o corpo da nota mudou depois da leitura" number 9001
        end considering
        set body of theNote to theContent
    end tell
end editNote

on moveNote(noteID, expectedName, expectedFolderID, destinationID)
    tell application "Notes"
        set theNote to note id noteID
        my confirmUnchanged(theNote, expectedName, expectedFolderID)
        if (password protected of theNote) then error "a nota passou a ser protegida por senha" number 9001
        move theNote to folder id destinationID
    end tell
end moveNote

on deleteNote(noteID, expectedName, expectedFolderID)
    tell application "Notes"
        set theNote to note id noteID
        my confirmUnchanged(theNote, expectedName, expectedFolderID)
        if (password protected of theNote) then error "a nota passou a ser protegida por senha" number 9001
        delete theNote
    end tell
end deleteNote
"""#

/// The error the script raises from its own last check, before it touches the
/// note. Any other error of a changing call came from Notes itself.
let nothingChangedError = 9001

// MARK: - Calling a handler with parameters

struct NotesError: Error {
    let number: Int
    let message: String
}

func fourCharCode(_ text: String) -> UInt32 {
    text.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
}

func scriptError(_ info: NSDictionary?) -> NotesError {
    let number = (info?[NSAppleScript.errorNumber] as? NSNumber)?.intValue ?? 0
    let message = (info?[NSAppleScript.errorMessage] as? String) ?? "erro desconhecido"
    return NotesError(number: number, message: message)
}

let script: NSAppleScript = {
    var info: NSDictionary?
    guard let compiled = NSAppleScript(source: scriptSource), compiled.compileAndReturnError(&info) else {
        FileHandle.standardError.write(Data("notes: o AppleScript interno não compila: \(scriptError(info).message)\n".utf8))
        exit(1)
    }
    return compiled
}()

/// Runs one handler of the fixed script. The values travel as Apple Event
/// parameters, so nothing typed by the caller is ever compiled as code.
func call(_ handler: String, _ arguments: [NSAppleEventDescriptor] = []) throws -> NSAppleEventDescriptor {
    let parameters = NSAppleEventDescriptor.list()
    for (index, argument) in arguments.enumerated() {
        parameters.insert(argument, at: index + 1)
    }
    let event = NSAppleEventDescriptor(
        eventClass: fourCharCode("ascr"),  // kASAppleScriptSuite
        eventID: fourCharCode("psbr"),     // kASSubroutineEvent
        targetDescriptor: nil,
        returnID: -1,                      // kAutoGenerateReturnID
        transactionID: 0)                  // kAnyTransactionID
    // AppleScript stores handler names in lowercase.
    event.setParam(NSAppleEventDescriptor(string: handler.lowercased()), forKeyword: fourCharCode("snam"))
    event.setParam(parameters, forKeyword: fourCharCode("----"))

    var info: NSDictionary?
    let result = script.executeAppleEvent(event, error: &info)
    if info != nil { throw scriptError(info) }
    return result
}

func text(_ value: String) -> NSAppleEventDescriptor {
    NSAppleEventDescriptor(string: value)
}

// An answer in an unexpected shape is an error, never a default: a missing
// "protected" flag read as "not protected" would let a change through.

func unexpected(_ what: String) -> NotesError {
    NotesError(number: 0, message: "resposta inesperada do Notes (\(what))")
}

func strings(_ list: NSAppleEventDescriptor, count: Int) throws -> [String] {
    guard list.numberOfItems == count else {
        throw unexpected("\(list.numberOfItems) itens, esperados \(count)")
    }
    return try (1...count).map { index in
        guard let value = list.atIndex(index)?.stringValue else { throw unexpected("o item \(index) não é texto") }
        return value
    }
}

func identifier(_ answer: NSAppleEventDescriptor) throws -> String {
    guard let value = answer.stringValue, !value.isEmpty else { throw unexpected("faltou o id") }
    return value
}

func flag(_ value: String) throws -> Bool {
    switch value {
    case "true": return true
    case "false": return false
    default: throw unexpected("\"\(value)\" onde cabia true ou false")
    }
}

// MARK: - Output

func fail(_ message: String, code: Int32 = 1) -> Never {
    // What was printed so far comes out first, so the error closes the output.
    fflush(stdout)
    FileHandle.standardError.write(Data("notes: \(message)\n".utf8))
    exit(code)
}

func explain(_ error: Error) -> String {
    guard let error = error as? NotesError else { return "\(error)" }
    switch error.number {
    case -1743:
        return "o macOS negou o acesso ao Notes. Libere em Ajustes do Sistema → Privacidade e Segurança → Automação."
    case -1728:
        return "o Notes não achou o item pedido (\(error.message))"
    default:
        return error.message
    }
}

/// Reports an error of the call that changes a note. Only the script's own
/// last check is known to have stopped before the change; after any other
/// error the change may be done, and saying "not changed" invites a repeat.
func failChange(_ error: Error, unchanged: String, doing: String, check: String) -> Never {
    if let error = error as? NotesError, error.number == nothingChangedError {
        fail("\(unchanged): \(error.message)")
    }
    fail("o Notes devolveu um erro ao \(doing) (\(explain(error))). Não sei dizer se a mudança foi feita: não repita o comando antes de conferir com: \(check)")
}

func shellQuoted(_ value: String) -> String {
    "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

let usage = """
Uso:
  notes tree
      Lista contas, pastas e a quantidade de notas de cada pasta.
  notes list <conta> <pasta> [subpasta ...]
      Lista o id e o título de cada nota da pasta, sem o conteúdo.
  notes create <arquivo.html> <conta> <pasta> [subpasta ...]
      Cria a nota com o HTML do arquivo, na pasta indicada, e a lê de volta.
  notes show <id da nota>
      Mostra a pasta, o título e o corpo de uma nota.
  notes edit <id da nota> <título atual> <arquivo.html>
      Troca o corpo inteiro da nota pelo HTML do arquivo e a lê de volta.
      Antes de trocar, mostra o corpo anterior.
  notes move <id da nota> <conta> <pasta> [subpasta ...]
      Move a nota para a pasta indicada e confere onde ela ficou.
  notes delete <id da nota> <título atual>
      Apaga a nota. O Notes a guarda por um tempo na pasta dos apagados
      (Recently Deleted), de onde `move` a traz de volta.

Age numa nota por vez. O <título atual> é a conferência de edit e delete: se
não for o título da nota desse id, nada muda. O HTML de create e de edit fica
em uma linha e começa por <div><h1># Título</h1></div>. Não cria, não renomeia
e não apaga pastas. Não edita, não move e não apaga nota protegida por senha.
Nos comandos que as mensagens sugerem, "notes" é este programa: rode-o pelo
mesmo caminho que usou agora.
"""

/// How the body of a note opens: the title, marked `# ` (not reviewed yet).
/// Every body this tool writes carries the mark, a new note or an edited one.
let unreviewedOpening = "<div><h1># "
let titleClosing = "</h1></div>"

/// The folder where Notes keeps deleted notes for a while. Notes reports it by
/// this name whatever the language of the system (seen on a pt-BR system).
let trashFolderName = "Recently Deleted"

/// Where a note is: the account and the folders down to the one that holds it.
struct Place {
    let folderID: String
    let account: String
    let folders: [String]

    var shown: String { ([account] + folders).joined(separator: " > ") }

    /// The arguments that name this place on the command line.
    var asArguments: String { ([account] + folders).map(shellQuoted).joined(separator: " ") }

    /// A note already deleted. Deleting it again destroys it for good, so
    /// the only thing left to do with it is to move it back out.
    var isTrash: Bool { folders == [trashFolderName] }
}

func place(folderID: String, trail: String) throws -> Place {
    let names = trail.components(separatedBy: "\u{1F}")
    guard !folderID.isEmpty, names.count >= 2, !names.contains("") else {
        throw unexpected("pasta da nota sem id ou sem caminho")
    }
    return Place(folderID: folderID, account: names[0], folders: Array(names.dropFirst()))
}

struct Note {
    let place: Place
    let title: String
    let body: String
}

func readNote(_ noteID: String) throws -> Note {
    let fields = try strings(try call("showNote", [text(noteID)]), count: 4)
    return Note(place: try place(folderID: fields[0], trail: fields[1]), title: fields[2], body: fields[3])
}

/// The state of a note before a change, without its body.
struct NoteFacts {
    let place: Place
    let title: String
    let locked: Bool
    let attachments: Int
}

func readFacts(_ noteID: String) throws -> NoteFacts {
    let fields = try strings(try call("noteFacts", [text(noteID)]), count: 5)
    guard let attachments = Int(fields[4]), attachments >= 0 else {
        throw unexpected("\"\(fields[4])\" onde cabia a quantidade de anexos")
    }
    return NoteFacts(
        place: try place(folderID: fields[0], trail: fields[1]), title: fields[2],
        locked: try flag(fields[3]), attachments: attachments)
}

/// Titles are compared as the user reads them: the same letters, whichever way
/// the accents are stored, and no stray space at the ends.
func sameTitle(_ one: String, _ other: String) -> Bool {
    func plain(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    return plain(one) == plain(other)
}

/// Reads the note that is about to be changed and stops unless it carries the
/// title the caller expects. Ids differ by one digit; titles do not.
func factsOfNote(_ noteID: String, titled expectedTitle: String, unchanged: String) -> NoteFacts {
    let facts: NoteFacts
    do {
        facts = try readFacts(noteID)
    } catch {
        fail("\(unchanged): \(explain(error))")
    }
    if !sameTitle(facts.title, expectedTitle) {
        fail("\(unchanged): o título não confere. A nota desse id se chama \"\(facts.title)\", na pasta \(facts.place.shown).")
    }
    if facts.place.isTrash {
        fail("\(unchanged): ela já foi apagada e está em \(trashFolderName). Para recuperá-la: notes move \(shellQuoted(noteID)) <conta> <pasta>")
    }
    return facts
}

func printNote(id noteID: String, _ note: Note) {
    print("id: \(noteID)")
    print("pasta: \(note.place.shown)")
    print("id da pasta: \(note.place.folderID)")
    print("título: \(note.title)")
    print("corpo:")
    print(note.body)
}

// MARK: - Commands

func runTree() {
    do {
        print(try call("listTree").stringValue ?? "", terminator: "")
    } catch {
        fail(explain(error))
    }
}

func runList(account: String, folders: [String]) {
    do {
        print(try call("listNotes", [text(account), folderPath(folders)]).stringValue ?? "", terminator: "")
    } catch {
        fail(explain(error))
    }
}

func runShow(_ noteID: String) {
    do {
        // A locked note gives no body; asking for it fails with an error
        // that does not say why.
        let facts = try readFacts(noteID)
        if facts.locked {
            fail("a nota \"\(facts.title)\", na pasta \(facts.place.shown), é protegida por senha: o Notes não entrega o corpo dela")
        }
        printNote(id: noteID, try readNote(noteID))
    } catch {
        fail(explain(error))
    }
}

/// Text with its numeric entities (&#35; &#x23;) and &nbsp; read as Notes
/// reads them, so a mark or a space written as an entity is still seen.
func decodedEntities(_ text: String) -> String {
    var result = text.replacingOccurrences(of: "&nbsp;", with: " ")
    let pattern = try! NSRegularExpression(pattern: "&#([xX][0-9a-fA-F]+|[0-9]+);")
    let whole = NSRange(result.startIndex..., in: result)
    for match in pattern.matches(in: result, range: whole).reversed() {
        guard let range = Range(match.range, in: result), let digits = Range(match.range(at: 1), in: result) else { continue }
        let code = result[digits]
        let value = code.first == "x" || code.first == "X" ? UInt32(code.dropFirst(), radix: 16) : UInt32(code)
        guard let value, let scalar = Unicode.Scalar(value) else { continue }
        // A no-break space counts as a space, as it does in &nbsp;.
        result.replaceSubrange(range, with: value == 160 ? " " : String(Character(scalar)))
    }
    return result
}

/// The body a note must have: one line of HTML whose first element is the
/// title, marked `# ` and not empty. Refusing here costs nothing; a note
/// written in the wrong shape has to be fixed by hand.
func loadBody(_ path: String) -> String {
    guard let raw = try? String(contentsOfFile: path, encoding: .utf8) else {
        fail("não consegui ler \(path) como UTF-8", code: 2)
    }
    let body = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if body.isEmpty { fail("o arquivo \(path) está vazio", code: 2) }
    if body.contains("\n") || body.contains("\r") {
        fail("o HTML precisa estar em uma linha só; o arquivo tem quebras de linha", code: 2)
    }
    if !body.hasPrefix(unreviewedOpening) {
        fail("o HTML precisa começar com <div><h1># Título</h1></div>; a marca \"# \" diz que a nota ainda não foi revisada", code: 2)
    }
    let afterMark = body.dropFirst(unreviewedOpening.count)
    guard let closing = afterMark.range(of: titleClosing) else {
        fail("o título precisa fechar com \(titleClosing), logo depois do texto dele", code: 2)
    }
    // The title is plain text. A tag inside it (a <br>, a second <div>) makes
    // Notes cut the title short, and the check below would read another one.
    let rawTitle = String(afterMark[..<closing.lowerBound])
    if rawTitle.contains("<") {
        fail("o título é só texto: tire as tags de dentro de <h1>…</h1>", code: 2)
    }
    // The title as Notes will show it: entities read, no spaces at the ends.
    let title = decodedEntities(rawTitle).trimmingCharacters(in: .whitespacesAndNewlines)
    if title.isEmpty { fail("o título está vazio: depois de \"# \" vem o nome da nota", code: 2) }
    // "# " again is a second mark; "#include" is a title that starts with #.
    if title == "#" || title.hasPrefix("# ") {
        fail("o título tem a marca \"# \" repetida; ela aparece uma vez só", code: 2)
    }
    return body
}

/// The path of the folder a note goes to. The folder of deleted notes is not
/// a destination: sending a note there is deleting it without the title check.
func destinationPath(_ names: [String]) -> NSAppleEventDescriptor {
    if names == [trashFolderName] {
        fail("\(trashFolderName) não serve de destino. Para apagar uma nota: notes delete <id da nota> <título atual>", code: 2)
    }
    return folderPath(names)
}

func folderPath(_ names: [String]) -> NSAppleEventDescriptor {
    let list = NSAppleEventDescriptor.list()
    for (index, name) in names.enumerated() {
        list.insert(text(name), at: index + 1)
    }
    return list
}

func runCreate(_ htmlPath: String, account: String, folders: [String]) {
    let body = loadBody(htmlPath)
    let destination = destinationPath(folders)

    let destinationID: String
    do {
        destinationID = try identifier(try call("folderIDAt", [text(account), destination]))
    } catch {
        fail("nota NÃO criada: \(explain(error))")
    }

    let noteID: String
    do {
        noteID = try identifier(try call("createNote", [text(body), text(destinationID)]))
    } catch {
        let whereToLook = ([account] + folders).map(shellQuoted).joined(separator: " ")
        fail("o Notes devolveu um erro ao criar a nota (\(explain(error))). Não sei dizer se ela foi criada: não crie de novo antes de conferir com: notes list \(whereToLook)")
    }

    // From here on the note exists: a failure must say so, or the caller
    // creates it a second time.
    let note: Note
    do {
        note = try readNote(noteID)
    } catch {
        print("id: \(noteID)")
        fail("a nota FOI criada, mas não consegui lê-la de volta (\(explain(error))). Não crie de novo; confira com: notes show \(shellQuoted(noteID))")
    }

    printNote(id: noteID, note)
    if note.place.folderID != destinationID {
        fail("a nota FOI criada, mas está em outra pasta (esperada \(destinationID)). Não crie de novo.")
    }
    print("pasta confere: sim")
}

func runEdit(_ noteID: String, title: String, htmlPath: String) {
    let body = loadBody(htmlPath)
    let before = factsOfNote(noteID, titled: title, unchanged: "nota NÃO alterada")

    // Setting the body rebuilds the note from the HTML: whatever the HTML
    // cannot carry is lost for good, and Notes keeps no earlier version.
    if before.locked {
        fail("nota NÃO alterada: ela é protegida por senha")
    }
    if before.attachments > 0 {
        fail("nota NÃO alterada: ela tem \(before.attachments) anexo(s), que a troca do corpo apagaria")
    }

    // The earlier body goes to the output first: it is the only copy left
    // once the change is made.
    let earlierBody: String
    do {
        earlierBody = try readNote(noteID).body
    } catch {
        fail("nota NÃO alterada: não consegui ler o corpo atual (\(explain(error)))")
    }
    print("corpo anterior:")
    print(earlierBody)
    // Out of the buffer now: a process killed during the change would take
    // the only copy of the earlier body with it.
    fflush(stdout)

    do {
        _ = try call("editNote", [text(noteID), text(before.title), text(before.place.folderID), text(earlierBody), text(body)])
    } catch {
        failChange(error, unchanged: "nota NÃO alterada", doing: "trocar o corpo da nota", check: "notes show \(shellQuoted(noteID))")
    }

    let note: Note
    do {
        note = try readNote(noteID)
    } catch {
        fail("a nota FOI alterada, mas não consegui lê-la de volta (\(explain(error))). Não edite de novo; confira com: notes show \(shellQuoted(noteID))")
    }
    print("nota alterada:")
    printNote(id: noteID, note)
    if note.place.folderID != before.place.folderID {
        fail("a nota FOI alterada, mas mudou de pasta (estava em \(before.place.shown)).")
    }
    print("pasta confere: sim")
}

func runMove(_ noteID: String, account: String, folders: [String]) {
    let destination = destinationPath(folders)

    let before: NoteFacts
    let destinationID: String
    do {
        before = try readFacts(noteID)
        destinationID = try identifier(try call("folderIDAt", [text(account), destination]))
    } catch {
        fail("nota NÃO movida: \(explain(error))")
    }

    // A locked note is the user's to move, in the app: nobody could read it
    // to judge where it belongs.
    if before.locked {
        fail("nota NÃO movida: ela é protegida por senha")
    }

    // Moving a note to the folder it is in has nothing to do, and the output
    // below still shows where it is.
    if before.place.folderID != destinationID {
        do {
            _ = try call("moveNote", [text(noteID), text(before.title), text(before.place.folderID), text(destinationID)])
        } catch {
            failChange(error, unchanged: "nota NÃO movida", doing: "mover a nota", check: "notes show \(shellQuoted(noteID))")
        }
    }

    let after: NoteFacts
    do {
        after = try readFacts(noteID)
    } catch {
        let whereToLook = ([account] + folders).map(shellQuoted).joined(separator: " ")
        fail("o Notes aceitou mover, mas não consegui conferir onde a nota ficou (\(explain(error))); o id dela pode ter mudado. Não mova de novo; procure \"\(before.title)\" com: notes list \(whereToLook)")
    }
    print("id: \(noteID)")
    print("título: \(after.title)")
    print("pasta anterior: \(before.place.shown)")
    print("pasta: \(after.place.shown)")
    print("id da pasta: \(after.place.folderID)")
    if after.place.folderID != destinationID {
        fail("a nota NÃO está na pasta pedida (esperada \(destinationID)).")
    }
    print("pasta confere: sim")
}

func runDelete(_ noteID: String, title: String) {
    let before = factsOfNote(noteID, titled: title, unchanged: "nota NÃO apagada")

    // What a locked note holds cannot be read, so nobody checked it before
    // deleting. That one is for the user, in the app.
    if before.locked {
        fail("nota NÃO apagada: ela é protegida por senha")
    }

    // Deleting is safe only where it can be undone: the account keeps deleted
    // notes in a folder this tool knows, and the folder the note leaves can be
    // named again without doubt, or the recovery command printed below fails.
    do {
        _ = try identifier(try call("folderIDAt", [text(before.place.account), folderPath([trashFolderName])]))
    } catch {
        fail("nota NÃO apagada: a conta \(before.place.account) não tem a pasta \(trashFolderName), e sem ela não sei se a nota poderia ser recuperada. Apague pelo aplicativo.")
    }
    do {
        let originID = try identifier(try call("folderIDAt", [text(before.place.account), folderPath(before.place.folders)]))
        if originID != before.place.folderID { throw unexpected("o caminho leva a outra pasta") }
    } catch {
        fail("nota NÃO apagada: a pasta \(before.place.shown) tem outra de mesmo nome, e eu não saberia devolver a nota a ela (\(explain(error))). Apague pelo aplicativo.")
    }

    do {
        _ = try call("deleteNote", [text(noteID), text(before.title), text(before.place.folderID)])
    } catch {
        failChange(error, unchanged: "nota NÃO apagada", doing: "apagar a nota", check: "notes show \(shellQuoted(noteID))")
    }

    print("id: \(noteID)")
    print("título: \(before.title)")
    print("pasta anterior: \(before.place.shown)")
    do {
        let after = try readFacts(noteID)
        print("pasta: \(after.place.shown)")
        if after.place.folderID == before.place.folderID {
            fail("o Notes aceitou apagar, mas a nota continua na mesma pasta. Não apague de novo; confira com: notes show \(shellQuoted(noteID))")
        }
        if !after.place.isTrash {
            fail("o Notes aceitou apagar, mas a nota foi para \(after.place.shown), e não para \(trashFolderName). Não apague de novo; confira com: notes show \(shellQuoted(noteID))")
        }
    } catch let error as NotesError where error.number == -1728 {
        fail("a nota FOI apagada e o Notes não a acha mais por esse id: não sei dizer se dá para recuperá-la.")
    } catch {
        fail("o Notes aceitou apagar, mas não consegui conferir (\(explain(error))). Não apague de novo; confira com: notes show \(shellQuoted(noteID))")
    }
    print("nota apagada: sim")
    print("para recuperar, enquanto o Notes a guardar em \(trashFolderName): notes move \(shellQuoted(noteID)) \(before.place.asArguments)")
}

// MARK: - Entry point

let arguments = Array(CommandLine.arguments.dropFirst())

switch arguments.first {
case "tree" where arguments.count == 1:
    runTree()
case "list" where arguments.count >= 3:
    runList(account: arguments[1], folders: Array(arguments[2...]))
case "show" where arguments.count == 2:
    runShow(arguments[1])
case "create" where arguments.count >= 4:
    runCreate(arguments[1], account: arguments[2], folders: Array(arguments[3...]))
case "edit" where arguments.count == 4:
    runEdit(arguments[1], title: arguments[2], htmlPath: arguments[3])
case "move" where arguments.count >= 4:
    runMove(arguments[1], account: arguments[2], folders: Array(arguments[3...]))
case "delete" where arguments.count == 3:
    runDelete(arguments[1], title: arguments[2])
case "help", "--help", "-h":
    print(usage)
default:
    FileHandle.standardError.write(Data((usage + "\n").utf8))
    exit(2)
}
