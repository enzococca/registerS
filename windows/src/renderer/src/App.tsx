import { useState } from 'react'
import type { RecordingFile } from '@shared/types'
import Home from './Home'
import Editor from './Editor'

export default function App(): React.JSX.Element {
  const [editing, setEditing] = useState<RecordingFile | null>(null)
  // Home stays mounted under the editor: it owns the recording state.
  return (
    <>
      <div hidden={editing !== null}>
        <Home onOpen={setEditing} visible={editing === null} />
      </div>
      {editing && <Editor file={editing} onBack={() => setEditing(null)} />}
    </>
  )
}
